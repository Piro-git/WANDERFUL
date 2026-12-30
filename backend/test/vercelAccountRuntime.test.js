import assert from "node:assert/strict";
import { generateKeyPairSync, sign } from "node:crypto";
import { readFileSync } from "node:fs";
import { createServer } from "node:http";
import test from "node:test";
import { createVercelEntrypoint } from "../api/index.js";
import { accountDatabaseConfiguration, isAccountPath } from "../src/accounts/vercelAccountRuntime.js";
import { OWNER_CA_FINGERPRINT } from "../src/ownerAccess/vercelOwnerRuntime.js";

const pem = readFileSync(new URL("./fixtures/supabase-public-ca-20261005.pem", import.meta.url), "utf8");
const developer = generateKeyPairSync("ec", { namedCurve: "prime256v1" });
const apple = generateKeyPairSync("rsa", { modulusLength: 2048 });
const key = (byte) => Buffer.alloc(32, byte).toString("base64url");
const PERSONAL_TOKEN = "A".repeat(43);
const env = Object.freeze({
  PERSONAL_TEST_ENABLED: "true",
  PERSONAL_TEST_TOKEN: PERSONAL_TOKEN,
  GOOGLE_API_KEY: "test-google-key",
  GRAPHHOPPER_API_KEY: "test-graphhopper-key",
  APPLE_ACCOUNT_ENABLED: "true",
  APPLE_ACCOUNT_CLIENT_IDS: "app.getwanderful.ios",
  APPLE_ACCOUNT_CLIENT_ID: "app.getwanderful.ios",
  APPLE_ACCOUNT_TEAM_ID: "ABCDE12345",
  APPLE_ACCOUNT_KEY_ID: "KEY1234567",
  APPLE_ACCOUNT_PRIVATE_KEY: developer.privateKey.export({ type: "pkcs8", format: "pem" }),
  APPLE_ACCOUNT_ENCRYPTION_KEY: key(1),
  APPLE_ACCOUNT_SUBJECT_HASH_KEY: key(2),
  APPLE_ACCOUNT_SESSION_HASH_KEY: key(3),
  APPLE_ACCOUNT_DATABASE_URL: "postgresql://wanderful_account_runtime.mbvzwsrtqcrwhvykugcd:synthetic@aws-0-eu-central-1.pooler.supabase.com:5432/postgres?sslmode=verify-full&sslrootcert=/tmp/wanderful-app-attest-ca.pem",
  APP_ATTEST_DATABASE_CA_PEM: pem,
  APP_ATTEST_DATABASE_CA_SHA256: OWNER_CA_FINGERPRINT
});

function identityToken(nonce) {
  const now = Math.floor(Date.now() / 1000);
  const content = [{ alg: "RS256", kid: "fixture" }, { iss: "https://appleid.apple.com", aud: "app.getwanderful.ios", sub: "apple-user", nonce, iat: now, exp: now + 300 }]
    .map((part) => Buffer.from(JSON.stringify(part)).toString("base64url")).join(".");
  return `${content}.${sign("RSA-SHA256", Buffer.from(content), apple.privateKey).toString("base64url")}`;
}

async function appleFetch(url) {
  if (url.endsWith("/auth/keys")) return { ok: true, json: async () => ({ keys: [{ ...apple.publicKey.export({ format: "jwk" }), kid: "fixture", alg: "RS256", use: "sig" }] }) };
  if (url.endsWith("/auth/token")) return { ok: true, json: async () => ({ id_token: identityToken("nonce"), refresh_token: "refresh" }) };
  throw new Error(`unexpected ${url}`);
}

function fixture({ ready = true, overrides = {}, fetchImpl = appleFetch } = {}) {
  const state = { pools: [], ended: 0, logs: [], queries: [] };
  class PoolClass {
    constructor(configuration) { this.configuration = configuration; state.pools.push(this); }
    on() {}
    connect() { throw new Error("unexpected"); }
    async query(sql) {
      state.queries.push(sql);
      if (sql.includes("AS ready")) return { rows: [{ ready }] };
      if (sql.startsWith("INSERT INTO apple_accounts")) return { rows: [{ account_id: "00000000-0000-4000-8000-000000000001" }] };
      return { rows: [] };
    }
    async end() { state.ended += 1; }
  }
  const handler = createVercelEntrypoint({ env: { ...env, ...overrides }, PoolClass, fetchImpl, accountLogger: { log: (line) => state.logs.push(line) } });
  return { state, handler };
}

async function withServer(handler, run) {
  const server = createServer(handler);
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  try { await run(`http://127.0.0.1:${server.address().port}`); } finally { await new Promise((resolve) => server.close(resolve)); }
}

const post = (url, body = {}, headers = {}) => fetch(url, { method: "POST", headers: { "Content-Type": "application/json", ...headers }, body: typeof body === "string" ? body : JSON.stringify(body) });

test("account paths are matched exactly by prefix and never cover planning", () => {
  for (const path of ["/api/account/delete", "/api/account/sign-out?x=1"]) assert.equal(isAccountPath(path), true);
  for (const path of ["/api/route", "/api/parse-intent", "/api/accounts", "/healthz", undefined]) assert.equal(isAccountPath(path), false);
});

test("account database accepts only the reviewed project, role and verified TLS", () => {
  const configuration = accountDatabaseConfiguration(env);
  assert.equal(new URL(configuration.connectionString).search, "");
  assert.equal(configuration.ssl.rejectUnauthorized, true);
  assert.equal(configuration.ssl.ca, pem);
  const url = env.APPLE_ACCOUNT_DATABASE_URL;
  for (const change of [
    { APPLE_ACCOUNT_DATABASE_URL: undefined },
    { APPLE_ACCOUNT_DATABASE_URL: url.replace("wanderful_account_runtime", "postgres") },
    { APPLE_ACCOUNT_DATABASE_URL: url.replace("wanderful_account_runtime", "wanderful_owner_runtime") },
    { APPLE_ACCOUNT_DATABASE_URL: url.replace(":5432", ":6543") },
    { APPLE_ACCOUNT_DATABASE_URL: url.replace("aws-0-eu-central-1.pooler.supabase.com", "evil.example.com") },
    { APPLE_ACCOUNT_DATABASE_URL: url.replace("verify-full", "require") },
    { APPLE_ACCOUNT_DATABASE_URL: `${url}&sslmode=disable` },
    { APPLE_ACCOUNT_DATABASE_URL: `${url}&host=evil.example.com` },
    { APP_ATTEST_DATABASE_CA_SHA256: "0".repeat(64) },
    { NODE_TLS_REJECT_UNAUTHORIZED: "0" }
  ]) assert.throws(() => accountDatabaseConfiguration({ ...env, ...change }));
});

test("without the flag the personal lane still hides every account path and opens no pool", async () => {
  const { state, handler } = fixture({ overrides: { APPLE_ACCOUNT_ENABLED: "false" } });
  await withServer(handler, async (base) => {
    assert.equal((await post(`${base}/api/account/apple/sign-in`)).status, 404);
    assert.equal((await fetch(`${base}/healthz`)).status, 200);
  });
  assert.equal(state.pools.length, 0);
});

test("sign-in works next to the personal lane, which keeps its own authentication", async () => {
  const { state, handler } = fixture();
  await withServer(handler, async (base) => {
    const signedIn = await post(`${base}/api/account/apple/sign-in`, { identityToken: identityToken("nonce"), authorizationCode: "code", nonce: "nonce" });
    assert.equal(signedIn.status, 200);
    const payload = await signedIn.json();
    assert.match(payload.sessionToken, /^[A-Za-z0-9_-]{43}$/);
    assert.equal(payload.accountID, "00000000-0000-4000-8000-000000000001");
    assert.equal((await post(`${base}/api/parse-intent`)).status, 401);
    const personal = await fetch(`${base}/api/personal/healthz`, { headers: { Authorization: `TrailMindRouteSession ${PERSONAL_TOKEN}` } });
    assert.equal(personal.status, 200);
    // The planning token is not an account session, and vice versa.
    assert.equal((await post(`${base}/api/account/sign-out`, {}, { Authorization: `Bearer ${PERSONAL_TOKEN}` })).status, 401);
    assert.equal((await post(`${base}/api/parse-intent`, {}, { Authorization: `Bearer ${payload.sessionToken}` })).status, 401);
    assert.equal(state.pools.length, 1);
    assert.equal(state.logs.some((line) => line.includes(payload.sessionToken) || line.includes(payload.accountID) || line.includes("refresh")), false);
  });
  assert.deepEqual(state.logs.map((line) => JSON.parse(line).statusCode), [200, 401]);
});

test("account requests are bounded and rejected before the database is used", async () => {
  const { state, handler } = fixture();
  await withServer(handler, async (base) => {
    assert.equal((await fetch(`${base}/api/account/delete`)).status, 404);
    assert.equal((await post(`${base}/api/account/unknown`)).status, 404);
    assert.equal((await post(`${base}/api/account/apple/sign-in`, "{")).status, 400);
    assert.equal((await post(`${base}/api/account/apple/sign-in`, "[]")).status, 400);
    assert.equal((await post(`${base}/api/account/apple/sign-in`, "{}", { "Content-Type": "text/plain" })).status, 400);
    assert.equal((await post(`${base}/api/account/apple/sign-in`, JSON.stringify({ identityToken: "x".repeat(33_000) }))).status, 413);
  });
  assert.equal(state.pools.length, 0);
});

test("one address cannot flood the account database, and others are unaffected", async () => {
  const { state, handler } = fixture();
  await withServer(handler, async (base) => {
    const signOut = (address) => post(`${base}/api/account/sign-out`, {}, { Authorization: `Bearer ${PERSONAL_TOKEN}`, "x-real-ip": address });
    for (let index = 0; index < 20; index += 1) assert.equal((await signOut("192.0.2.1")).status, 401);
    const queries = state.queries.length;
    const limited = await signOut("192.0.2.1");
    assert.equal(limited.status, 429);
    assert.deepEqual(await limited.json(), { error: { code: "too_many_requests" } });
    assert.equal(state.queries.length, queries);
    assert.equal((await signOut("192.0.2.2")).status, 401);
  });
  assert.equal(state.logs.some((line) => line.includes("192.0.2.")), false);
});

test("a wider database role or incomplete configuration closes only the account lane", async () => {
  for (const options of [{ ready: false }, { overrides: { APPLE_ACCOUNT_PRIVATE_KEY: "not a key" } }, { overrides: { APPLE_ACCOUNT_DATABASE_URL: "" } }]) {
    const { state, handler } = fixture(options);
    await withServer(handler, async (base) => {
      const rejected = await post(`${base}/api/account/apple/sign-in`, { identityToken: identityToken("nonce"), authorizationCode: "code", nonce: "nonce" });
      assert.equal(rejected.status, 503);
      assert.deepEqual(await rejected.json(), { error: { code: "account_unavailable" } });
      const personal = await fetch(`${base}/api/personal/healthz`, { headers: { Authorization: `TrailMindRouteSession ${PERSONAL_TOKEN}` } });
      assert.equal(personal.status, 200);
    });
    assert.equal(state.ended, state.pools.length);
    assert.equal(state.queries.some((sql) => sql.startsWith("INSERT")), false);
  }
});

test("shared outings stay closed until they are switched on", async () => {
  const { handler, state } = fixture();
  await withServer(handler, async (base) => {
    assert.equal((await post(`${base}/api/account/outings/list`)).status, 404);
    assert.equal((await fetch(`${base}/api/account/outings/preview`, { method: "OPTIONS", headers: { Origin: "https://getwanderful.app" } })).status, 404);
  });
  assert.equal(state.pools.length, 0);
});

test("shared outings need a session, and only the invitation page may ask from a browser", async () => {
  const { handler, state } = fixture({ overrides: { SHARED_OUTINGS_ENABLED: "true" } });
  const page = { Origin: "https://getwanderful.app" };
  await withServer(handler, async (base) => {
    assert.equal((await post(`${base}/api/account/outings/list`)).status, 401);
    const preflight = await fetch(`${base}/api/account/outings/preview`, { method: "OPTIONS", headers: page });
    assert.deepEqual([preflight.status, preflight.headers.get("access-control-allow-origin")], [204, page.Origin]);
    for (const [origin, allowed] of [[page.Origin, page.Origin], ["https://example.com", null]]) {
      const answer = await post(`${base}/api/account/outings/preview`, { token: "x".repeat(32) }, { Origin: origin });
      assert.deepEqual([answer.status, (await answer.json()).error.code, answer.headers.get("access-control-allow-origin")], [410, "invitation_ended", allowed]);
    }
    assert.equal((await fetch(`${base}/api/account/outings/list`, { method: "OPTIONS", headers: page })).status, 404);
    // A route is larger than any account request.
    assert.equal((await post(`${base}/api/account/outings/sync`, { routes: { x: "A".repeat(200_000) } })).status, 401);
  });
  assert.equal(state.logs.some((line) => line.includes("x".repeat(32))), false, "invitation tokens are never logged");
});
