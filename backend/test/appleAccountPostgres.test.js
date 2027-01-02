import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";
import pg from "pg";
import { createAccountDataProtector, PostgresAccountSessionRepository, PostgresAppleAccountRepository } from "../src/accounts/postgresAccountRepository.js";
import { requireAccountDatabase } from "../src/accounts/vercelAccountRuntime.js";

const url = process.env.ACCOUNT_TEST_POSTGRES_URL;
const sql = (path) => readFile(new URL(path, import.meta.url), "utf8");

// Run through scripts/run-account-postgres-tests.js.
test("real PostgreSQL account role, tables, sessions and deletion", { skip: !url }, async () => {
  const address = new URL(url);
  assert.equal(address.hostname, "127.0.0.1", "Only disposable local PostgreSQL is permitted");
  assert.equal(address.pathname, "/account_test");
  const as = (user) => { const target = new URL(url); target.username = user; return new pg.Pool({ connectionString: target.href, max: 2 }); };
  const admin = new pg.Pool({ connectionString: url, max: 2 });
  let operator; let runtime; let appSecurity;
  try {
    // Mirrors the hosted project: the operator is no superuser, only a role
    // creator that may act as the schema owner.
    await admin.query(`
      CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
      CREATE ROLE trailmind_app_owner NOLOGIN;
      CREATE ROLE app_security_runtime_role LOGIN NOINHERIT;
      CREATE ROLE hosted_operator LOGIN CREATEROLE;
      GRANT trailmind_app_owner TO hosted_operator WITH INHERIT FALSE, SET TRUE;
      CREATE SCHEMA trailmind_app AUTHORIZATION trailmind_app_owner;
      REVOKE ALL ON SCHEMA trailmind_app FROM PUBLIC;
      GRANT USAGE ON SCHEMA trailmind_app TO app_security_runtime_role;
      SET ROLE trailmind_app_owner;
      CREATE TABLE trailmind_app.installations (id text PRIMARY KEY);
      RESET ROLE;`);
    operator = as("hosted_operator");
    const setup = await sql("../sql/apple-account-runtime-v1.sql");
    const privileges = await operator.query(`
      SELECT has_schema_privilege('trailmind_app', 'USAGE') AS direct,
             pg_has_role('trailmind_app_owner', 'SET') AS can_switch
    `);
    assert.deepEqual(privileges.rows, [{ direct: false, can_switch: true }]);
    async function expectRefusal() {
      const client = await operator.connect();
      try { await assert.rejects(() => client.query(setup), /apple_account_schema_gate_failed/); }
      finally { await client.query("ROLLBACK"); client.release(); }
    }

    // A partially provisioned schema must be refused even before the login exists.
    for (const table of ["apple_accounts", "apple_account_sessions"]) {
      await admin.query(`CREATE TABLE trailmind_app.${table} (id uuid)`);
      await expectRefusal();
      await admin.query(`DROP TABLE trailmind_app.${table}`);
    }
    await operator.query(setup);
    await expectRefusal();

    const role = await admin.query("SELECT rolpassword IS NULL AS unset, rolconnlimit FROM pg_authid WHERE rolname = 'wanderful_account_runtime'");
    assert.deepEqual(role.rows, [{ unset: true, rolconnlimit: 8 }]);

    // Migration 012 stays the tracked definition: running it later changes nothing.
    const columns = () => admin.query("SELECT table_name, column_name, data_type, is_nullable, column_default FROM information_schema.columns WHERE table_schema = 'trailmind_app' AND table_name LIKE 'apple_%' ORDER BY 1, ordinal_position").then(({ rows }) => rows);
    const before = await columns();
    assert.equal(before.length, 11);
    const migration = await sql("../migrations/012_apple_accounts.sql");
    await admin.query(`BEGIN; SET LOCAL ROLE trailmind_app_owner; SET LOCAL search_path = trailmind_app; ${migration} COMMIT;`);
    assert.deepEqual(await columns(), before);
    await admin.query(`CREATE SCHEMA migration_only; SET search_path = migration_only; ${migration} RESET search_path;`);
    const only = await admin.query("SELECT table_name, column_name, data_type, is_nullable, column_default FROM information_schema.columns WHERE table_schema = 'migration_only' ORDER BY 1, ordinal_position");
    assert.deepEqual(only.rows, before);

    runtime = as("wanderful_account_runtime");
    await requireAccountDatabase(runtime);
    await assert.rejects(() => requireAccountDatabase(admin), /account_database_unavailable/);
    for (const [grant, undo] of [
      ["GRANT SELECT ON trailmind_app.installations TO wanderful_account_runtime", "REVOKE SELECT ON trailmind_app.installations FROM wanderful_account_runtime"],
      ["GRANT SELECT ON trailmind_app.apple_accounts TO app_security_runtime_role", "REVOKE SELECT ON trailmind_app.apple_accounts FROM app_security_runtime_role"],
      ["ALTER TABLE trailmind_app.apple_accounts DISABLE ROW LEVEL SECURITY", "ALTER TABLE trailmind_app.apple_accounts ENABLE ROW LEVEL SECURITY"],
      ["REVOKE DELETE ON trailmind_app.apple_accounts FROM wanderful_account_runtime", "GRANT DELETE ON trailmind_app.apple_accounts TO wanderful_account_runtime"]
    ]) {
      await admin.query(`SET ROLE trailmind_app_owner; ${grant}; RESET ROLE`);
      await assert.rejects(() => requireAccountDatabase(runtime), /account_database_unavailable/, grant);
      await admin.query(`SET ROLE trailmind_app_owner; ${undo}; RESET ROLE`);
      await requireAccountDatabase(runtime);
    }
    await assert.rejects(() => runtime.query("SELECT * FROM trailmind_app.installations"), { code: "42501" });
    await assert.rejects(() => runtime.query("CREATE TABLE trailmind_app.extra (id text)"), { code: "42501" });
    appSecurity = as("app_security_runtime_role");
    await assert.rejects(() => appSecurity.query("SELECT * FROM trailmind_app.apple_accounts"), { code: "42501" });

    const key = (byte) => Buffer.alloc(32, byte).toString("base64url");
    const accounts = new PostgresAppleAccountRepository({ pool: runtime, protector: createAccountDataProtector({ encryptionKey: key(1), subjectHashKey: key(2) }) });
    let offset = 0;
    const sessions = new PostgresAccountSessionRepository({ pool: runtime, tokenHashKey: key(3), now: () => Date.now() + offset });
    const first = await accounts.upsertAppleAccount({ appleSubject: "subject-a", refreshToken: "refresh-1", email: "ignored@example.invalid" });
    const again2 = await accounts.upsertAppleAccount({ appleSubject: "subject-a", refreshToken: "refresh-2" });
    const other = await accounts.upsertAppleAccount({ appleSubject: "subject-b", refreshToken: "refresh-b" });
    assert.equal(first.id, again2.id);
    const emails = await admin.query("SELECT email_ciphertext FROM trailmind_app.apple_accounts");
    assert.ok(emails.rows.every(row => row.email_ciphertext === null));
    assert.equal((await accounts.findByID(first.id)).refreshToken, "refresh-2");
    const stored = JSON.stringify((await admin.query("SELECT * FROM trailmind_app.apple_accounts")).rows);
    for (const secret of ["subject-a", "refresh-2"]) assert.equal(stored.includes(secret), false);

    const [a, b, c, d] = ["a", "b", "c", "d"].map((letter) => letter.repeat(43));
    const bearer = (token) => `Bearer ${token}`;
    const session = await sessions.create({ accountID: first.id, opaqueToken: a });
    assert.deepEqual(await sessions.require(bearer(a)), { id: session.id, accountID: first.id });
    await sessions.invalidate(session.id);
    await assert.rejects(() => sessions.require(bearer(a)), { code: "unauthorized" });
    offset = -31 * 86_400_000;
    await sessions.create({ accountID: first.id, opaqueToken: b });
    offset = 0;
    await assert.rejects(() => sessions.require(bearer(b)), { code: "unauthorized" });
    await sessions.create({ accountID: other.id, opaqueToken: d });
    await sessions.create({ accountID: first.id, opaqueToken: c });
    const count = async (id) => Number((await admin.query("SELECT count(*) FROM trailmind_app.apple_account_sessions WHERE account_id = $1", [id])).rows[0].count);
    assert.equal(await count(first.id), 1, "ended sessions of the account are removed at the next sign-in");

    await accounts.deleteAccountData(first.id);
    await sessions.invalidateAll(first.id);
    assert.equal(await accounts.findByID(first.id), null);
    assert.equal(await count(first.id), 0);
    await assert.rejects(() => sessions.require(bearer(c)), { code: "unauthorized" });
    assert.equal((await sessions.require(bearer(d))).accountID, other.id);
  } finally {
    await Promise.all([admin, operator, runtime, appSecurity].filter(Boolean).map((pool) => pool.end()));
  }
});
