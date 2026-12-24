import assert from "node:assert/strict";
import { createPublicKey, generateKeyPairSync, sign, verify } from "node:crypto";
import { test } from "node:test";
import { createAppleClientSecretProvider } from "../src/accounts/appleClientSecret.js";
import { appleAuthorizationCodeExchanger, appleTokenRevoker, createAppleJwksProvider, createAppleSignInEndpoint, verifyAppleIdentityToken } from "../src/accounts/appleSignIn.js";
import { createAccountDataProtector, PostgresAccountSessionRepository, PostgresAppleAccountRepository } from "../src/accounts/postgresAccountRepository.js";

const pair = generateKeyPairSync("rsa", { modulusLength: 2048 });
const jwk = pair.publicKey.export({ format: "jwk" });
Object.assign(jwk, { kid: "fixture", kty: "RSA", alg: "RS256", use: "sig" });
function token(claims, header = { alg: "RS256", kid: "fixture" }) {
  const h = Buffer.from(JSON.stringify(header)).toString("base64url");
  const p = Buffer.from(JSON.stringify(claims)).toString("base64url");
  return `${h}.${p}.${sign("RSA-SHA256", Buffer.from(`${h}.${p}`), pair.privateKey).toString("base64url")}`;
}
const claims = { iss: "https://appleid.apple.com", aud: "app.getwanderful.ios", sub: "apple-user", nonce: "nonce", iat: 999, exp: 2_000 };

test("verifies an Apple RS256 ID token, audience, expiry and nonce", async () => {
  const result = await verifyAppleIdentityToken(token(claims), "nonce", ["app.getwanderful.ios"], { key: async () => jwk }, () => 1_000);
  assert.equal(result.sub, "apple-user");
});

test("rejects ES256 client-secret-style tokens, nonce, expiry, audience and future issue time", async () => {
  const invalid = [["wrong", {}, undefined], ["nonce", { exp: 1 }, undefined], ["nonce", { aud: "other" }, undefined], ["nonce", { iat: 1_301 }, undefined], ["nonce", {}, { alg: "ES256", kid: "fixture" }]];
  for (const [nonce, changed, header] of invalid) {
    await assert.rejects(() => verifyAppleIdentityToken(token({ ...claims, ...changed }, header), nonce, ["app.getwanderful.ios"], { key: async () => jwk }, () => 1_000));
  }
});

test("JWKS provider accepts only Apple RSA signing keys and refreshes for a rotated kid", async () => {
  let calls = 0;
  const provider = createAppleJwksProvider({ fetchImpl: async () => ({ ok: true, json: async () => ({ keys: [calls++ === 0 ? { ...jwk, kid: "old" } : jwk, { ...jwk, kty: "EC", crv: "P-256" }] }) }) });
  assert.equal((await provider.key("fixture")).kid, "fixture");
  assert.equal(calls, 2);
});

test("account sign-in requires a server code exchange and deletion does not succeed when revocation fails", async () => {
  const accounts = { upsertAppleAccount: async () => ({ id: "account" }), findByID: async () => ({ id: "account", refreshToken: "stored" }), matchesAppleSubject: async () => true, deleteAccountData: async () => assert.fail("must not delete") };
  const sessions = { create: async () => ({ opaqueToken: "session" }), require: async () => ({ id: "session", accountID: "account" }), invalidate: async () => {}, invalidateAll: async () => assert.fail("must not invalidate") };
  assert.throws(() => createAppleSignInEndpoint({ clientIDs: ["app.getwanderful.ios"], accounts, sessions }));
  const endpoint = createAppleSignInEndpoint({ clientIDs: ["app.getwanderful.ios"], accounts, sessions, jwks: { key: async () => jwk }, tokenExchange: async () => ({ identityToken: token(claims), refreshToken: "refresh" }), tokenRevoker: async () => { const error = new Error("revocation"); error.code = "apple_revocation_failed"; throw error; }, now: () => 1_000 });
  const result = await endpoint("/api/account/delete", { identityToken: token(claims), authorizationCode: "code", nonce: "nonce" }, { headers: { authorization: "Bearer session" } });
  assert.equal(result.statusCode, 400);
  assert.equal(result.payload.error.code, "apple_revocation_failed");
});

test("JWKS provider does not let made-up key IDs trigger a request each time", async () => {
  let calls = 0; let time = 0;
  const provider = createAppleJwksProvider({ clock: () => time, fetchImpl: async () => { calls += 1; return { ok: true, json: async () => ({ keys: [jwk] }) }; } });
  for (const kid of ["a", "b", "c", "d"]) await assert.rejects(() => provider.key(kid), { code: "unknown_apple_key" });
  assert.equal(calls, 2);
  time = 60_000;
  await assert.rejects(() => provider.key("e"), { code: "unknown_apple_key" });
  assert.equal(calls, 3);
});

function deletionFixture(overrides = {}) {
  const calls = { exchanged: [], revoked: [], deleted: [] };
  const accounts = { upsertAppleAccount: async () => ({ id: "account" }), findByID: async () => ({ id: "account", refreshToken: "stored" }), matchesAppleSubject: async (_account, subject) => subject === "apple-user", deleteAccountData: async id => { calls.deleted.push(id); } };
  const sessions = { create: async () => ({ opaqueToken: "session" }), require: async () => ({ id: "session", accountID: "account" }), invalidate: async () => {}, invalidateAll: async () => {} };
  const endpoint = createAppleSignInEndpoint({
    clientIDs: ["app.getwanderful.ios"], accounts, sessions, jwks: { key: async () => jwk }, now: () => 1_000,
    tokenExchange: async ({ authorizationCode }) => {
      calls.exchanged.push(authorizationCode);
      if (authorizationCode !== "fresh") { const error = new Error("code"); error.code = "apple_token_exchange_failed"; throw error; }
      return { identityToken: token(claims), refreshToken: "fresh-refresh" };
    },
    tokenRevoker: async value => { calls.revoked.push(value); },
    ...overrides
  });
  const remove = body => endpoint("/api/account/delete", { identityToken: token(claims), nonce: "nonce", ...body }, { headers: {} });
  return { calls, endpoint, remove };
}

test("sign-in discards contact claims even if Apple included them", async () => {
  let received;
  const { endpoint } = deletionFixture({
    accounts: {
      matchesAppleSubject: async () => true,
      upsertAppleAccount: async fields => { received = fields; return { id: "account" }; }
    }
  });
  const result = await endpoint("/api/account/apple/sign-in", {
    identityToken: token({ ...claims, email: "private@example.invalid", name: "Example" }),
    nonce: "nonce", authorizationCode: "fresh"
  });
  assert.equal(result.statusCode, 200);
  assert.deepEqual(received, { appleSubject: "apple-user", refreshToken: "fresh-refresh" });
  assert.deepEqual(result.payload, { accountID: "account", sessionToken: "session" });
});

test("deletion needs a fresh one-time code for the same person and then revokes and deletes", async () => {
  const { calls, remove } = deletionFixture();
  assert.equal((await remove({})).payload.error.code, "invalid_request");
  assert.equal((await remove({ authorizationCode: "replayed" })).payload.error.code, "apple_token_exchange_failed");
  const other = await remove({ authorizationCode: "fresh", identityToken: token({ ...claims, sub: "someone-else" }) });
  assert.deepEqual([other.statusCode, other.payload.error.code], [403, "reauthentication_failed"]);
  assert.deepEqual([calls.revoked, calls.deleted], [[], []]);
  assert.deepEqual((await remove({ authorizationCode: "fresh" })).payload, { deleted: true });
  assert.deepEqual([calls.revoked, calls.deleted], [["stored", "fresh-refresh"], ["account"]]);
});

test("a code that belongs to another Apple subject cannot delete the account or open a session", async () => {
  const { calls, endpoint, remove } = deletionFixture({ tokenExchange: async () => ({ identityToken: token({ ...claims, sub: "someone-else" }), refreshToken: "fresh-refresh" }) });
  assert.equal((await remove({ authorizationCode: "fresh" })).payload.error.code, "apple_token_exchange_failed");
  const signIn = await endpoint("/api/account/apple/sign-in", { identityToken: token(claims), authorizationCode: "fresh", nonce: "nonce" });
  assert.equal(signIn.payload.error.code, "apple_token_exchange_failed");
  assert.deepEqual([calls.revoked, calls.deleted], [[], []]);
});

test("Apple's exchanged ID token may omit the nonce but may not carry a different one", async () => {
  const signIn = async exchangedClaims => {
    const { endpoint } = deletionFixture({ tokenExchange: async () => ({ identityToken: token(exchangedClaims), refreshToken: "fresh-refresh" }) });
    return endpoint("/api/account/apple/sign-in", { identityToken: token(claims), authorizationCode: "fresh", nonce: "nonce" });
  };
  const { nonce: _nonce, ...withoutNonce } = claims;
  assert.equal((await signIn(withoutNonce)).statusCode, 200);
  assert.equal((await signIn({ ...claims, nonce: "other" })).payload.error.code, "invalid_nonce");
  // The token the app sends always needs the nonce.
  await assert.rejects(() => verifyAppleIdentityToken(token(withoutNonce), "nonce", ["app.getwanderful.ios"], { key: async () => jwk }, () => 1_000), { code: "invalid_nonce" });
});

test("internal failures are reported without their internal code", async () => {
  const { remove } = deletionFixture({ tokenRevoker: async () => { const error = new Error("relation apple_accounts"); error.code = "42501"; throw error; } });
  assert.deepEqual(await remove({ authorizationCode: "fresh" }), { statusCode: 503, payload: { error: { code: "account_unavailable" } } });
});

test("client secret is a short-lived ES256 token signed on demand and renewed before it expires", async () => {
  const developer = generateKeyPairSync("ec", { namedCurve: "prime256v1" });
  const privateKey = developer.privateKey.export({ type: "pkcs8", format: "pem" });
  let time = 1_000;
  const options = { teamID: "ABCDE12345", keyID: "KEY1234567", clientID: "app.getwanderful.ios", privateKey, now: () => time };
  const secret = createAppleClientSecretProvider(options);
  const [header, payload, signature] = secret().split(".");
  assert.deepEqual(JSON.parse(Buffer.from(header, "base64url")), { alg: "ES256", kid: "KEY1234567" });
  assert.deepEqual(JSON.parse(Buffer.from(payload, "base64url")), { iss: "ABCDE12345", iat: 1_000, exp: 1_600, aud: "https://appleid.apple.com", sub: "app.getwanderful.ios" });
  assert.equal(verify("sha256", Buffer.from(`${header}.${payload}`), { key: createPublicKey(developer.publicKey.export({ type: "spki", format: "pem" })), dsaEncoding: "ieee-p1363" }, Buffer.from(signature, "base64url")), true);
  const first = secret(); time = 1_539; assert.equal(secret(), first); time = 1_540; assert.notEqual(secret(), first);
  const rsa = pair.privateKey.export({ type: "pkcs8", format: "pem" });
  for (const change of [{ teamID: "short" }, { keyID: undefined }, { clientID: "" }, { privateKey: "nonsense" }, { privateKey: rsa }]) {
    assert.throws(() => createAppleClientSecretProvider({ ...options, ...change }), error => !error.message.includes("nonsense"));
  }

  const requests = [];
  const fetchImpl = async (url, request) => { requests.push([url, Object.fromEntries(request.body)]); return { ok: true, json: async () => ({ id_token: "id", refresh_token: "refresh" }) }; };
  await appleAuthorizationCodeExchanger({ clientID: "app.getwanderful.ios", clientSecret: secret, fetchImpl })({ authorizationCode: "code" });
  await appleTokenRevoker({ clientID: "app.getwanderful.ios", clientSecret: secret, fetchImpl })("refresh");
  assert.deepEqual(requests, [
    ["https://appleid.apple.com/auth/token", { client_id: "app.getwanderful.ios", client_secret: secret(), code: "code", grant_type: "authorization_code" }],
    ["https://appleid.apple.com/auth/revoke", { client_id: "app.getwanderful.ios", client_secret: secret(), token: "refresh", token_type_hint: "refresh_token" }]
  ]);
});

test("account protector encrypts sensitive values and uses stable keyed subject hashes", () => {
  const key = Buffer.alloc(32, 7).toString("base64url");
  const protector = createAccountDataProtector({ encryptionKey: key, subjectHashKey: Buffer.alloc(32, 8).toString("base64url") });
  const encrypted = protector.encrypt("refresh-token");
  assert.notEqual(encrypted, "refresh-token");
  assert.equal(protector.decrypt(encrypted), "refresh-token");
  assert.equal(protector.subjectHash("apple-user"), protector.subjectHash("apple-user"));
  assert.notEqual(protector.subjectHash("apple-user"), protector.subjectHash("other-user"));
});

test("durable repositories encrypt tokens, require bearer sessions and remove only account-scoped records", async () => {
  const key = Buffer.alloc(32, 11).toString("base64url"); const protector = createAccountDataProtector({ encryptionKey: key, subjectHashKey: Buffer.alloc(32, 12).toString("base64url") });
  const state = { account: undefined, sessions: new Map(), deletedCloudData: false };
  const query = async (sql, values = []) => {
    if (sql.startsWith("INSERT INTO apple_accounts")) { state.account = { id: values[0], subject: values[1], refresh: values[2] }; return { rows: [{ account_id: values[0] }] }; }
    if (sql.startsWith("SELECT account_id")) return { rows: state.account?.id === values[0] ? [{ account_id: state.account.id, apple_subject_hash: state.account.subject, refresh_token_ciphertext: state.account.refresh }] : [] };
    if (sql.startsWith("INSERT INTO apple_account_sessions")) { state.sessions.set(values[0], { id: values[0], account: values[1], hash: values[2], revoked: false }); return { rows: [] }; }
    if (sql.startsWith("SELECT session_id")) { const session = [...state.sessions.values()].find(item => item.hash === values[0] && !item.revoked); return { rows: session ? [{ session_id: session.id, account_id: session.account }] : [] }; }
    if (sql.startsWith("UPDATE apple_account_sessions SET revoked_at")) { for (const item of state.sessions.values()) if (item.id === values[0] || item.account === values[0]) item.revoked = true; return { rows: [] }; }
    if (sql.startsWith("DELETE FROM apple_accounts")) { if (state.account?.id === values[0]) state.account = undefined; return { rows: [] }; }
    return { rows: [] };
  };
  const pool = { query, connect: async () => ({ query, release() {} }) };
  const accounts = new PostgresAppleAccountRepository({ pool, protector, deleteOwnedCloudData: async (_client, id) => { assert.equal(id, state.account.id); state.deletedCloudData = true; } });
  const sessions = new PostgresAccountSessionRepository({ pool, tokenHashKey: "session-key", now: () => 0 });
  const account = await accounts.upsertAppleAccount({ appleSubject: "apple-user", email: "person@example.invalid", refreshToken: "refresh-secret" });
  assert.notEqual(state.account.refresh, "refresh-secret");
  assert.equal((await accounts.findByID(account.id)).refreshToken, "refresh-secret");
  assert.equal(await accounts.matchesAppleSubject(await accounts.findByID(account.id), "apple-user"), true);
  const token = "a".repeat(43); const session = await sessions.create({ accountID: account.id, opaqueToken: token });
  assert.equal((await sessions.require(`Bearer ${token}`)).accountID, account.id);
  await sessions.invalidate(session.id);
  await assert.rejects(() => sessions.require(`Bearer ${token}`));
  await accounts.deleteAccountData(account.id);
  assert.equal(state.deletedCloudData, true); assert.equal(state.account, undefined);
});
