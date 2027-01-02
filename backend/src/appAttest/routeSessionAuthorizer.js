import { assertDynamicResearchBudget } from "../operations/dynamicResearchBudget.js";
import { DYNAMIC_LIMITS } from "../dynamicResearch/planner.js";
import { appAttestError } from "./appAttestErrors.js";
import {
  assertRequestId,
  decodeBase64Url,
  hashOpaqueValue
} from "./clientData.js";

const AUTHORIZATION_PREFIX = "TrailMindRouteSession ";
const LEASE_TIMEOUT_MARGIN_MS = 1_000;
const ENABLED_PROVIDER_FLAG_VALUES = new Set(["true", "yes", "1"]);

export function createRouteSessionAuthorizer(options) {
  // An endpoint with an allowance of its own names it in limits. Running routes are counted together.
  return createSessionAuthorizer(options, "route", { ...routeAuthorizationConfiguration(options?.env ?? process.env), ...options?.limits });
}

export function createIntentSessionAuthorizer(options) {
  return createSessionAuthorizer(options, "intent", intentAuthorizationConfiguration(options?.env ?? process.env));
}

function createSessionAuthorizer(options, scope, configuration) {
  const repository = options?.repository;
  const env = options?.env ?? process.env;
  if (!repository || (env.NODE_ENV === "production" && repository.isDurable !== true)) {
    return unavailableAuthorizer();
  }

  return {
    async authorize(context) {
      const authorization = header(context.headers, "authorization");
      if (typeof authorization !== "string" || !authorization.startsWith(AUTHORIZATION_PREFIX)) {
        throw appAttestError("route_session_invalid");
      }
      const token = authorization.slice(AUTHORIZATION_PREFIX.length);
      decodeBase64Url(token, { expectedLength: 32, maxLength: 64 });
      const requestId = assertRequestId(header(context.headers, "x-trailmind-request-id"));
      if (!Number.isInteger(context.cost) || context.cost < 1) {
        throw appAttestError("route_session_invalid");
      }
      // Check every admission, including fresh sessions and midnight budget rollover.
      // Reserve enough validity for the complete lease; never reset durable counters.
      try {
        assertDynamicResearchBudget(env);
      } catch {
        throw appAttestError("authorization_unavailable");
      }
      const access = await repository.consumeRouteAccess({
        scope,
        allowance: configuration.allowance,
        tokenHash: hashOpaqueValue(token),
        requestId,
        cost: context.cost,
        providerEnabled: configuration.providerEnabled,
        installationMaximumCost: configuration.installationMaximumCost,
        installationWindowMs: configuration.installationWindowMs,
        globalMaximumCost: configuration.globalMaximumCost,
        globalWindowMs: configuration.globalWindowMs,
        globalMaximumConcurrency: configuration.globalMaximumConcurrency,
        leaseTtlMs: configuration.leaseTtlMs
      });
      return {
        authorized: true,
        rateLimitKey: access.installationId,
        limitsConsumed: true,
        remainingCost: access.remainingCost,
        async release() {
          await repository.releaseRouteLease(access.leaseId);
        }
      };
    }
  };
}

export function routeAuthorizationConfiguration(env = process.env) {
  const leaseTtlMs =
    integer(env.ROUTE_GLOBAL_LEASE_TTL_SECONDS, env.DYNAMIC_RESEARCH_ENABLED === "true" ? 180 : 90, 10, 600) * 1_000;
  const timeoutMs =
    integer(env.ROUTE_REQUEST_TIMEOUT_MS, 30_000, 1_000, 60_000);
  if (Math.max(timeoutMs, env.DYNAMIC_RESEARCH_ENABLED === "true" ? DYNAMIC_LIMITS.deadlineMs : 0) > leaseTtlMs - LEASE_TIMEOUT_MARGIN_MS) {
    throw appAttestError("authorization_unavailable");
  }
  return {
    providerEnabled: providerFlagEnabled(env.ROUTE_PROVIDER_ENABLED),
    installationMaximumCost: integer(env.APP_ATTEST_INSTALLATION_MAX_COST, 60, 1, 10_000),
    installationWindowMs: integer(env.APP_ATTEST_INSTALLATION_WINDOW_SECONDS, 300, 10, 86_400) * 1_000,
    globalMaximumCost: integer(env.ROUTE_GLOBAL_MAX_COST, 5_000, 1, 1_000_000),
    globalWindowMs: integer(env.ROUTE_GLOBAL_WINDOW_SECONDS, 60, 1, 86_400) * 1_000,
    globalMaximumConcurrency: integer(env.ROUTE_GLOBAL_MAX_CONCURRENCY, 20, 1, 1_000),
    leaseTtlMs
  };
}

export function intentAuthorizationConfiguration(env = process.env) {
  return {
    providerEnabled: providerFlagEnabled(env.INTENT_PROVIDER_ENABLED),
    requestCost: integer(env.INTENT_REQUEST_COST, 3, 1, 12),
    installationMaximumCost: integer(env.APP_ATTEST_INTENT_INSTALLATION_MAX_COST, 30, 1, 10_000),
    installationWindowMs: integer(env.APP_ATTEST_INTENT_INSTALLATION_WINDOW_SECONDS, 300, 10, 86_400) * 1_000,
    globalMaximumCost: integer(env.INTENT_GLOBAL_MAX_COST, 1_000, 1, 1_000_000),
    globalWindowMs: integer(env.INTENT_GLOBAL_WINDOW_SECONDS, 60, 1, 86_400) * 1_000,
    globalMaximumConcurrency: integer(env.INTENT_GLOBAL_MAX_CONCURRENCY, 10, 1, 1_000),
    leaseTtlMs: integer(env.INTENT_GLOBAL_LEASE_TTL_SECONDS, 60, 10, 600) * 1_000
  };
}

export function providerFlagEnabled(value) {
  return typeof value === "string" &&
    ENABLED_PROVIDER_FLAG_VALUES.has(value.trim().toLowerCase());
}

function unavailableAuthorizer() {
  return {
    async authorize() {
      throw appAttestError("authorization_unavailable");
    }
  };
}

function header(headers, name) {
  const value = headers?.[name] ?? headers?.[name.toLowerCase()];
  return Array.isArray(value) ? undefined : value;
}

function integer(value, fallback, minimum, maximum) {
  if (value === undefined || value === "") return fallback;
  const number = Number(value);
  if (!Number.isInteger(number) || number < minimum || number > maximum) {
    throw appAttestError("authorization_unavailable");
  }
  return number;
}
