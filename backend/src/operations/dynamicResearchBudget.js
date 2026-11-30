// Dynamic research is deliberately a low-volume, durable release lane. The
// database-backed App Attest authorizer enforces the corresponding daily
// windows; this module makes an operator explicitly choose their cap before
// that authorizer is reachable. It is not a provider-currency meter.
import { DYNAMIC_LIMITS } from "../dynamicResearch/planner.js";

export const DYNAMIC_RESEARCH_REQUEST_COST = 12;
// Hard code bound for DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT. The operator picks
// the actual daily limit (1..this value) per deployment; nothing above it is
// ever accepted, whatever the environment says.
export const MAXIMUM_DAILY_DYNAMIC_RESEARCH_REQUESTS = 5_000;
// Cost-unit floor for the intent and route cost keys: the ceiling is never
// below this, so a deployment that was valid with the former fixed bound stays valid.
export const MINIMUM_DYNAMIC_RESEARCH_COST_CEILING = 120;
// Concurrency ceiling for the route and intent scopes. It stays 2 unless the
// operator explicitly sets DYNAMIC_RESEARCH_CONCURRENCY_CEILING (1..20).
export const DEFAULT_DYNAMIC_RESEARCH_CONCURRENCY_CEILING = 2;
export const MAXIMUM_DYNAMIC_RESEARCH_CONCURRENCY_CEILING = 20;

export function dynamicResearchBudgetConfiguration(env) {
  if (env.DYNAMIC_RESEARCH_ENABLED !== "true") return undefined;

  const approvalId = env.DYNAMIC_RESEARCH_BUDGET_APPROVAL_ID;
  if (typeof approvalId !== "string" ||
      !/^[A-Za-z0-9][A-Za-z0-9._-]{2,119}$/.test(approvalId)) {
    unavailable();
  }

  const dailyRequestLimit = boundedInteger(
    env.DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT,
    1,
    MAXIMUM_DAILY_DYNAMIC_RESEARCH_REQUESTS
  );
  const maximumCost = dailyRequestLimit * DYNAMIC_RESEARCH_REQUEST_COST;
  for (const key of ["ROUTE_GLOBAL_MAX_COST", "APP_ATTEST_INSTALLATION_MAX_COST"]) {
    const value = boundedInteger(env[key], DYNAMIC_RESEARCH_REQUEST_COST, maximumCost);
    // A partly chargeable request would make the advertised cap misleading.
    if (value % DYNAMIC_RESEARCH_REQUEST_COST !== 0) unavailable();
  }
  for (const key of ["ROUTE_GLOBAL_WINDOW_SECONDS", "APP_ATTEST_INSTALLATION_WINDOW_SECONDS"]) {
    if (env[key] !== "86400") unavailable();
  }

  return Object.freeze({
    approvalId,
    dailyRequestLimit,
    requestCost: DYNAMIC_RESEARCH_REQUEST_COST
  });
}

// Largest value the route/intent global and per-installation cost keys may take
// for this deployment: the declared daily request limit at 12 units each (one
// plan plus about three intent parses), but never below the former fixed 120.
// Throws like the budget itself when the daily request limit is missing/invalid.
export function dynamicResearchCostCeiling(env) {
  const dailyRequestLimit = boundedInteger(
    env.DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT,
    1,
    MAXIMUM_DAILY_DYNAMIC_RESEARCH_REQUESTS
  );
  return Math.max(MINIMUM_DYNAMIC_RESEARCH_COST_CEILING, dailyRequestLimit * DYNAMIC_RESEARCH_REQUEST_COST);
}

// Largest value ROUTE_GLOBAL_MAX_CONCURRENCY / INTENT_GLOBAL_MAX_CONCURRENCY may take.
export function dynamicResearchConcurrencyCeiling(env) {
  // An empty value means "not set", like the other optional integers in productionConfiguration.js.
  const configured = env.DYNAMIC_RESEARCH_CONCURRENCY_CEILING;
  return boundedInteger(
    configured === undefined || configured === "" ? DEFAULT_DYNAMIC_RESEARCH_CONCURRENCY_CEILING : configured,
    1,
    MAXIMUM_DYNAMIC_RESEARCH_CONCURRENCY_CEILING
  );
}

export function assertDynamicResearchBudget(env) {
  if (env.DYNAMIC_RESEARCH_ENABLED === "true") dynamicResearchExecutionLimits(env);
  return dynamicResearchBudgetConfiguration(env);
}

export function dynamicResearchExecutionLimits(env) {
  return Object.freeze({
    ...DYNAMIC_LIMITS,
    routes: boundedInteger(env.DYNAMIC_RESEARCH_MAX_ROUTES ?? DYNAMIC_LIMITS.routes, 1, DYNAMIC_LIMITS.routes),
    generations: boundedInteger(env.DYNAMIC_RESEARCH_MAX_GENERATIONS ?? DYNAMIC_LIMITS.generations,
      1, DYNAMIC_LIMITS.generations),
    currentInformationGenerations: boundedInteger(
      env.DYNAMIC_RESEARCH_MAX_CURRENT_INFORMATION_GENERATIONS ?? DYNAMIC_LIMITS.currentInformationGenerations,
      1, DYNAMIC_LIMITS.currentInformationGenerations)
  });
}

function boundedInteger(value, minimum, maximum) {
  const number = Number(value);
  if (!Number.isInteger(number) || number < minimum || number > maximum) unavailable();
  return number;
}

function unavailable() {
  throw new TypeError("dynamic_research_budget_unavailable");
}
