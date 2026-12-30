import pg from "pg";
import { prepareVercelDatabaseCA, VERCEL_DATABASE_CA_PATH } from "../operations/vercelDatabaseCA.js";
import { OWNER_CA_FINGERPRINT, OWNER_POOLER_HOST, OWNER_PROJECT_REF } from "../ownerAccess/vercelOwnerRuntime.js";
import { INVITATION_PAGE_ORIGIN, INVITATION_PREVIEW_PATH, OUTINGS_BODY_LIMIT_BYTES, OUTINGS_PREFIX } from "../outings/outingsEndpoint.js";
import { createAppleAccountRuntime, sharedOutingsEnabled } from "./accountRuntime.js";

export const ACCOUNT_DATABASE_ROLE = "wanderful_account_runtime";
export const ACCOUNT_PATHS = Object.freeze([
  "/api/account/apple/sign-in",
  "/api/account/sign-out",
  "/api/account/delete"
]);
const BODY_LIMIT_BYTES = 32_768;
const REQUESTS_PER_CLIENT = 20;
/** Opening an outing asks once, and every change sends one more request. */
const OUTING_REQUESTS_PER_CLIENT = 90;
const ACCOUNT_TABLES = ["apple_accounts", "apple_account_sessions"];
const OUTING_TABLES = ["shared_outings", "shared_outing_members", "shared_outing_routes"];
const CLIENT_WINDOW_MS = 60_000;

export function accountLaneEnabled(env) {
  return env?.APPLE_ACCOUNT_ENABLED === "true";
}

export function isAccountPath(url) {
  return typeof url === "string" && url.split("?", 1)[0].startsWith("/api/account/");
}

/** Accepts only the reviewed project, the narrow account role and verified TLS. */
export function accountDatabaseConfiguration(env, { fs } = {}) {
  const unavailable = () => { throw new Error("account_database_configuration_unavailable"); };
  let url;
  try { url = new URL(env.APPLE_ACCOUNT_DATABASE_URL); } catch { unavailable(); }
  const parameters = [...url.searchParams.keys()].sort().join();
  if (
    env.NODE_TLS_REJECT_UNAUTHORIZED === "0" ||
    !["postgres:", "postgresql:"].includes(url.protocol) ||
    url.hostname !== OWNER_POOLER_HOST || url.port !== "5432" || url.pathname !== "/postgres" || url.hash ||
    decodeURIComponent(url.username) !== `${ACCOUNT_DATABASE_ROLE}.${OWNER_PROJECT_REF}` || !url.password ||
    parameters !== "sslmode,sslrootcert" ||
    url.searchParams.get("sslmode") !== "verify-full" ||
    url.searchParams.get("sslrootcert") !== VERCEL_DATABASE_CA_PATH ||
    env.APP_ATTEST_DATABASE_CA_SHA256 !== OWNER_CA_FINGERPRINT
  ) unavailable();
  prepareVercelDatabaseCA({ ...env, APP_ATTEST_DATABASE_URL: url.href }, { fs });
  // Remove libpq URL TLS switches before pg parses the URL, so the explicit
  // Node TLS CA/hostname validation cannot be replaced by connection options.
  url.search = "";
  return {
    connectionString: url.href,
    ssl: { rejectUnauthorized: true, ca: env.APP_ATTEST_DATABASE_CA_PEM },
    max: 2,
    connectionTimeoutMillis: 5_000,
    idleTimeoutMillis: 30_000,
    statement_timeout: 5_000,
    query_timeout: 6_000,
    idle_in_transaction_session_timeout: 10_000
  };
}

/** Refuses to run accounts with a role or tables wider than the reviewed setup in
 * `sql/apple-account-runtime-v1.sql` and, for shared outings, `sql/shared-outings-v1.sql`. */
export async function requireAccountDatabase(pool, { outings = false } = {}) {
  const { rows } = await pool.query(`
    SELECT current_user = $1
      AND NOT (r.rolsuper OR r.rolbypassrls OR r.rolcreatedb OR r.rolcreaterole OR r.rolreplication OR r.rolinherit)
      AND NOT EXISTS (SELECT 1 FROM pg_auth_members m WHERE m.member = r.oid)
      AND (SELECT count(*) = cardinality($2::text[]) AND bool_and(c.relrowsecurity AND pg_get_userbyid(c.relowner) <> current_user
            AND has_table_privilege(c.oid, 'SELECT') AND has_table_privilege(c.oid, 'INSERT')
            AND has_table_privilege(c.oid, 'UPDATE') AND has_table_privilege(c.oid, 'DELETE')
            AND NOT has_table_privilege(c.oid, 'TRUNCATE,REFERENCES,TRIGGER')
            AND NOT EXISTS (SELECT 1 FROM pg_roles o WHERE o.rolname IN ('anon', 'authenticated', 'service_role', 'app_security_runtime_role')
              AND has_table_privilege(o.oid, c.oid, 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')))
          FROM pg_class c
          WHERE c.oid IN (SELECT to_regclass(name) FROM unnest($2::text[]) AS name))
      AND NOT EXISTS (SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
          WHERE n.nspname = 'trailmind_app' AND c.relkind IN ('r', 'p', 'v', 'm')
            AND c.relname <> ALL ($3::text[])
            AND has_table_privilege(c.oid, 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'))
      AS ready
    FROM pg_roles r WHERE r.rolname = current_user`, [
      ACCOUNT_DATABASE_ROLE, outings ? [...ACCOUNT_TABLES, ...OUTING_TABLES] : ACCOUNT_TABLES, [...ACCOUNT_TABLES, ...OUTING_TABLES]
    ]);
  if (rows[0]?.ready !== true) throw new Error("account_database_unavailable");
}

/** Stops one address from flooding the database with invented tokens. Counts only
 * in this instance's memory for a minute; Vercel sets `x-real-ip` itself, so a
 * client cannot choose it. A flood from many addresses is the firewall's job. */
function createClientLimit(limit) {
  let startedAt = 0;
  let requests = new Map();
  return (request) => {
    if (Date.now() - startedAt >= CLIENT_WINDOW_MS) {
      startedAt = Date.now();
      requests = new Map();
    }
    const client = request.headers["x-real-ip"] ?? request.socket.remoteAddress;
    const count = (requests.get(client) ?? 0) + 1;
    requests.set(client, count);
    return count <= limit;
  };
}

/** Serves only the account endpoints. They carry their own authentication (Apple
 * sign-in or an account session), so they work next to either planning lane and
 * never lend their database access to it. */
export function createVercelAccountHandler({ env = process.env, PoolClass = pg.Pool, fetchImpl = globalThis.fetch, logger = console } = {}) {
  const allowsClient = createClientLimit(REQUESTS_PER_CLIENT);
  const allowsOutingClient = createClientLimit(OUTING_REQUESTS_PER_CLIENT);
  const sharesOutings = sharedOutingsEnabled(env);
  let admission;
  async function lane() {
    admission ??= (async () => {
      const pool = new PoolClass(accountDatabaseConfiguration(env));
      pool.on("error", () => {});
      try {
        const runtime = createAppleAccountRuntime({ env, pool, fetchImpl });
        await requireAccountDatabase(pool, { outings: sharesOutings });
        return runtime;
      } catch (error) {
        await pool.end().catch(() => {});
        throw error;
      }
    })();
    try { return await admission; } catch (error) { admission = undefined; throw error; }
  }

  return async function accountHandler(request, response) {
    const path = request.url.split("?", 1)[0];
    const isOuting = sharesOutings && path.startsWith(OUTINGS_PREFIX);
    const isInvitationPage = isOuting && path === INVITATION_PREVIEW_PATH && request.headers.origin === INVITATION_PAGE_ORIGIN;
    const browserHeaders = isInvitationPage ? { "Access-Control-Allow-Origin": INVITATION_PAGE_ORIGIN, Vary: "Origin" } : {};
    if (isInvitationPage && request.method === "OPTIONS") {
      response.writeHead(204, { ...browserHeaders, "Access-Control-Allow-Methods": "POST", "Access-Control-Allow-Headers": "Content-Type", "Access-Control-Max-Age": "600" });
      return response.end();
    }
    let result;
    if (request.method !== "POST" || !(isOuting || ACCOUNT_PATHS.includes(path))) {
      result = failure(404, "not_found");
    } else if (!(isOuting ? allowsOutingClient : allowsClient)(request)) {
      result = failure(429, "too_many_requests");
    } else {
      try {
        const body = await readBody(request, isOuting ? OUTINGS_BODY_LIMIT_BYTES : BODY_LIMIT_BYTES);
        const { endpoint, outingsEndpoint } = await lane();
        result = await (isOuting ? outingsEndpoint : endpoint)(path, body, { headers: request.headers });
      } catch (error) {
        result = error?.code === "invalid_request" || error?.code === "request_too_large"
          ? failure(error.code === "request_too_large" ? 413 : 400, error.code)
          : failure(503, "account_unavailable");
      }
      // Outcome only: never tokens, codes, account IDs or addresses.
      try { logger.log(JSON.stringify({ event: "account_request", path, statusCode: result.statusCode, errorCode: result.payload?.error?.code })); } catch {}
    }
    const serialized = JSON.stringify(result.payload);
    response.writeHead(result.statusCode, {
      ...browserHeaders,
      "Cache-Control": "no-store",
      "Content-Type": "application/json; charset=utf-8",
      "Content-Length": Buffer.byteLength(serialized, "utf8"),
      "X-Content-Type-Options": "nosniff"
    });
    response.end(serialized);
  };
}

async function readBody(request, limit) {
  if (!/^application\/json(?:\s*;|$)/i.test(request.headers["content-type"] ?? "")) throw coded("invalid_request");
  const chunks = [];
  let size = 0;
  for await (const chunk of request) {
    size += chunk.length;
    if (size > limit) throw coded("request_too_large");
    chunks.push(chunk);
  }
  let body;
  try { body = JSON.parse(Buffer.concat(chunks).toString("utf8") || "{}"); } catch { throw coded("invalid_request"); }
  if (!body || typeof body !== "object" || Array.isArray(body)) throw coded("invalid_request");
  return body;
}

function coded(code) { return Object.assign(new Error(code), { code }); }
function failure(statusCode, code) { return { statusCode, payload: { error: { code } } }; }
