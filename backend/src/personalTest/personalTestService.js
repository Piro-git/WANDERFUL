// Personal device test lane for the owner's own iPhone (free Apple signing,
// no App Attest). One long-lived bearer token from the Vercel environment,
// a per-instance daily request cap, and the unchanged planning endpoints.
// Provider keys stay on the server; the token only admits planning requests.
import { createHash, timingSafeEqual } from "node:crypto";
import { AppAttestError } from "../appAttest/appAttestErrors.js";
import { createIntentRequestHandler } from "../server.js";

export const PERSONAL_TEST_PATHS = Object.freeze([
  "/api/parse-intent",
  "/api/route",
  "/api/edit-route",
  "/api/plan-talk",
  "/api/llm-plan-route"
]);
const TOKEN_PATTERN = /^[A-Za-z0-9_-]{43}$/;
const REQUEST_ID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const DAY_MS = 86_400_000;

export function personalTestEnabled(env) {
  return env?.PERSONAL_TEST_ENABLED === "true";
}

/** Closed provider environment: inherited flags cannot widen this lane. */
export function personalTestConfiguration(env) {
  const token = env.PERSONAL_TEST_TOKEN?.trim();
  if (!TOKEN_PATTERN.test(token ?? "") || Buffer.from(token, "base64url").toString("base64url") !== token) {
    throw new Error("personal_test_token_invalid");
  }
  if (!env.GOOGLE_API_KEY?.trim() || !env.GRAPHHOPPER_API_KEY?.trim()) {
    throw new Error("personal_test_provider_keys_missing");
  }
  const dailyRequests = boundedInteger(env.PERSONAL_TEST_DAILY_REQUESTS, 40, 1, 200);
  const model = env.GOOGLE_MODEL?.trim() || "gemini-3.8-flash";
  if (!/^gemini-[a-z0-9.-]+$/.test(model)) throw new Error("personal_test_model_invalid");
  return Object.freeze({
    token,
    dailyRequests,
    providerEnv: Object.freeze({
      NODE_ENV: "development",
      TRAILMIND_RELEASE_STAGE: "local",
      AI_PROVIDER: "google",
      GOOGLE_MODEL: model,
      GOOGLE_API_KEY: env.GOOGLE_API_KEY,
      GRAPHHOPPER_API_KEY: env.GRAPHHOPPER_API_KEY,
      ...(env.DYNAMIC_HIKING_PROVIDER ? { DYNAMIC_HIKING_PROVIDER: env.DYNAMIC_HIKING_PROVIDER } : {}),
      ...(env.DYNAMIC_HIKING_LOOP_PROVIDER ? { DYNAMIC_HIKING_LOOP_PROVIDER: env.DYNAMIC_HIKING_LOOP_PROVIDER } : {}),
      // Optional map archives. Without them hiking loops are only estimated.
      ...Object.fromEntries(["DYNAMIC_HIKING_JUNCTIONS_ARCHIVE", "DYNAMIC_HIKING_TERRAIN_ARCHIVE", "DYNAMIC_HIKING_PLACES_ARCHIVE"]
        .filter((key) => env[key]?.trim()).map((key) => [key, env[key].trim()])),
      ...([env.DYNAMIC_HIKING_PROVIDER, env.DYNAMIC_HIKING_LOOP_PROVIDER].includes('openrouteservice') ? { OPENROUTESERVICE_API_KEY: env.OPENROUTESERVICE_API_KEY } : {}),
      INTENT_PROVIDER_ENABLED: "true",
      INTENT_PROVIDER_HEDGE_DELAY_MS: env.INTENT_PROVIDER_HEDGE_DELAY_MS,
      ROUTE_PROVIDER_ENABLED: "true",
      LLM_FIRST_PLANNING_ENABLED: "true",
      OUTDOOR_RESEARCH_PLANNING_ENABLED: "true",
      OUTDOOR_ROUTABLE_HIGHLIGHT_ACCESS_ENABLED: "true",
      DYNAMIC_RESEARCH_ENABLED: "true",
      DYNAMIC_WEB_RESEARCH_ENABLED: "true",
      DYNAMIC_INTERACTIVE_WEB_RESEARCH_ENABLED: env.DYNAMIC_INTERACTIVE_WEB_RESEARCH_ENABLED,
      DYNAMIC_WEB_RESEARCH_PROTOCOL: env.DYNAMIC_WEB_RESEARCH_PROTOCOL === "interactions"
        ? "interactions" : "generate_content",
      DYNAMIC_RESEARCH_USER_AGENT: env.DYNAMIC_RESEARCH_USER_AGENT?.trim() ||
        "Wanderful/0.1 (personal test; https://github.com/Piro-git/WANDERFUL)",
      DYNAMIC_RESEARCH_BUDGET_APPROVAL_ID: "personal-test",
      DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT: "10",
      ROUTE_GLOBAL_MAX_COST: "120",
      ROUTE_GLOBAL_WINDOW_SECONDS: "86400",
      APP_ATTEST_INSTALLATION_MAX_COST: "120",
      APP_ATTEST_INSTALLATION_WINDOW_SECONDS: "86400",
      INTENT_REQUEST_COST: "3",
      ROUTE_REQUEST_TIMEOUT_MS: "30000",
      ROUTE_MAX_DISTANCE_METERS: "200000",
      APP_ATTEST_ALLOW_IN_MEMORY: "false",
      ROUTE_ALLOW_INSECURE_LOCAL_ROUTING: "false",
      INTENT_ALLOW_INSECURE_LOCAL_PARSING: "false",
      INTENT_ALLOW_DETERMINISTIC_MOCK: "false",
      ...(env.OSM_PLACES_SUPABASE_URL || env.OSM_PLACES_SUPABASE_KEY ? {
        OSM_PLACES_SUPABASE_URL: env.OSM_PLACES_SUPABASE_URL,
        OSM_PLACES_SUPABASE_KEY: env.OSM_PLACES_SUPABASE_KEY
      } : {}),
      // Worldwide place discovery outside the Supabase copy (geoapifyPlaces.js).
      ...(env.GEOAPIFY_API_KEY ? { GEOAPIFY_API_KEY: env.GEOAPIFY_API_KEY } : {})
    })
  });
}

/** Bearer check plus a simple daily cap. Serverless instances count separately. */
export function createPersonalTestSession({ token, dailyRequests, now = Date.now }) {
  const digest = createHash("sha256").update(token).digest();
  let windowStart = now();
  let used = 0;
  const seen = new Set();

  function verify(headers) {
    const value = headers?.authorization;
    if (typeof value !== "string" || !value.startsWith("TrailMindRouteSession ")) {
      throw new AppAttestError("route_session_invalid");
    }
    const candidate = createHash("sha256").update(value.slice("TrailMindRouteSession ".length)).digest();
    if (!timingSafeEqual(candidate, digest)) throw new AppAttestError("route_session_invalid");
  }

  return {
    verify,
    async authorize({ headers, cost, signal }) {
      verify(headers);
      const id = headers?.["x-trailmind-request-id"];
      if (!REQUEST_ID_PATTERN.test(id ?? "") || !Number.isInteger(cost) || cost < 1 || cost > 12 || signal?.aborted) {
        throw new AppAttestError("route_session_invalid");
      }
      if (now() - windowStart >= DAY_MS) {
        windowStart = now();
        used = 0;
        seen.clear();
      }
      if (seen.has(id.toLowerCase())) throw new AppAttestError("request_replayed");
      if (used >= dailyRequests) throw new AppAttestError("app_attest_rate_limited");
      seen.add(id.toLowerCase());
      used += 1;
      return {
        authorized: true,
        limitsConsumed: true,
        rateLimitKey: "personal-test",
        remainingCost: 12,
        async release() {}
      };
    }
  };
}

export function createPersonalTestHandler({ env = process.env, now, ...dependencies } = {}) {
  let state;
  function runtime() {
    if (state) return state;
    const configuration = personalTestConfiguration(env);
    const session = createPersonalTestSession({ ...configuration, now });
    const handler = createIntentRequestHandler({
      // The planning diagnostics exclude prompts, names and coordinates.
      logger: { info(event) { console.log(JSON.stringify(event)); } },
      ...dependencies,
      env: configuration.providerEnv,
      authorizer: session,
      intentAuthorizer: session,
      exposeIntentDiagnostics: true
    });
    state = { session, handler };
    return state;
  }

  return async function personalTestHandler(request, response) {
    const path = typeof request.url === "string" ? request.url.split("?", 1)[0] : "";
    let current;
    try { current = runtime(); }
    catch { return sendJson(response, 503, { error: { code: "service_unavailable", message: "The personal test backend is not configured." } }); }
    if (request.method === "GET" && path === "/api/personal/healthz") {
      try { current.session.verify(request.headers); }
      catch { return sendJson(response, 401, { error: { code: "route_session_invalid", message: "Unauthorized." } }); }
      return sendJson(response, 200, { status: "ready", mode: "personal-test" });
    }
    if (request.method !== "POST" || !PERSONAL_TEST_PATHS.includes(path)) {
      return sendJson(response, 404, { error: { code: "not_found", message: "Not found." } });
    }
    try { current.session.verify(request.headers); }
    catch { return sendJson(response, 401, { error: { code: "route_session_invalid", message: "Unauthorized." } }); }
    return current.handler(request, response);
  };
}

function boundedInteger(value, fallback, minimum, maximum) {
  if (value === undefined || value === "") return fallback;
  const number = Number(value);
  if (!Number.isInteger(number) || number < minimum || number > maximum) throw new Error("personal_test_limit_invalid");
  return number;
}

function sendJson(response, statusCode, payload) {
  const serialized = JSON.stringify(payload);
  response.writeHead(statusCode, {
    "Cache-Control": "no-store",
    "Content-Type": "application/json; charset=utf-8",
    "Content-Length": Buffer.byteLength(serialized, "utf8"),
    "X-Content-Type-Options": "nosniff"
  });
  response.end(serialized);
}
