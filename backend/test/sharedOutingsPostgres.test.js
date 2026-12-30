import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { readFile } from "node:fs/promises";
import test from "node:test";
import pg from "pg";
import { createAccountDataProtector, PostgresAppleAccountRepository } from "../src/accounts/postgresAccountRepository.js";
import { requireAccountDatabase } from "../src/accounts/vercelAccountRuntime.js";
import { PostgresOutingRepository } from "../src/outings/postgresOutingRepository.js";

const url = process.env.OUTINGS_TEST_POSTGRES_URL;
const sql = (path) => readFile(new URL(path, import.meta.url), "utf8");
const LOOK = { color: "meadow", headwear: null, outfit: null, companion: null };
const key = (byte) => Buffer.alloc(32, byte).toString("base64url");
const summary = { title: "Runde", distanceMeters: 12_000, durationSeconds: 9_000, ascentMeters: 300 };

// Run through scripts/run-account-postgres-tests.js.
test("real PostgreSQL shared outings: people, changes, invitation, leaving and account deletion", { skip: !url }, async () => {
  assert.equal(new URL(url).hostname, "127.0.0.1", "Only disposable local PostgreSQL is permitted");
  const as = (user) => { const target = new URL(url); target.username = user; return new pg.Pool({ connectionString: target.href, max: 4 }); };
  const admin = new pg.Pool({ connectionString: url, max: 2 });
  let operator; let runtime;
  try {
    await admin.query(`CREATE SCHEMA trailmind_app AUTHORIZATION trailmind_app_owner; REVOKE ALL ON SCHEMA trailmind_app FROM PUBLIC; DROP ROLE IF EXISTS wanderful_account_runtime;`);
    operator = as("hosted_operator");
    await operator.query(await sql("../sql/apple-account-runtime-v1.sql"));
    runtime = as("wanderful_account_runtime");
    await requireAccountDatabase(runtime);
    await assert.rejects(() => requireAccountDatabase(runtime, { outings: true }), /account_database_unavailable/, "sharing stays closed without its tables");

    const setup = await sql("../sql/shared-outings-v1.sql");
    await operator.query(setup);
    const again = await operator.connect();
    try { await assert.rejects(() => again.query(setup), /shared_outings_schema_gate_failed/); } finally { await again.query("ROLLBACK"); again.release(); }
    await requireAccountDatabase(runtime, { outings: true });
    await requireAccountDatabase(runtime); // The tables may exist while sharing is switched off.
    await admin.query("SET ROLE trailmind_app_owner; GRANT SELECT ON trailmind_app.shared_outings TO anon; RESET ROLE");
    await assert.rejects(() => requireAccountDatabase(runtime, { outings: true }), /account_database_unavailable/);
    await admin.query("SET ROLE trailmind_app_owner; REVOKE SELECT ON trailmind_app.shared_outings FROM anon; RESET ROLE");

    // Migration 013 stays the tracked definition: running it later changes nothing.
    const columns = (schema) => admin.query("SELECT table_name, column_name, data_type, is_nullable, column_default FROM information_schema.columns WHERE table_schema = $1 AND table_name LIKE 'shared_%' ORDER BY 1, ordinal_position", [schema]).then(({ rows }) => rows);
    const migrations = `${await sql("../migrations/012_apple_accounts.sql")} ${await sql("../migrations/013_shared_outings.sql")}`;
    const before = await columns("trailmind_app");
    await admin.query(`BEGIN; SET LOCAL ROLE trailmind_app_owner; SET LOCAL search_path = trailmind_app; ${migrations} COMMIT;`);
    assert.deepEqual(await columns("trailmind_app"), before);
    await admin.query(`CREATE SCHEMA outings_migration_only; SET search_path = outings_migration_only; ${migrations} RESET search_path;`);
    assert.deepEqual(await columns("outings_migration_only"), before);

    const protector = createAccountDataProtector({ encryptionKey: key(1), subjectHashKey: key(2) });
    let clock = Date.now();
    const outings = new PostgresOutingRepository({ pool: runtime, protector, tokenHashKey: key(3), now: () => clock });
    const accounts = new PostgresAppleAccountRepository({ pool: runtime, protector, deleteOwnedCloudData: (client, id) => outings.leaveAll(client, id) });
    const [kim, mia, eve] = await Promise.all(["kim", "mia", "eve"].map(async (name) => (await accounts.upsertAppleAccount({ appleSubject: name, refreshToken: name })).id));

    const id = randomUUID(); const me = randomUUID(); const ben = randomUUID(); const route = randomUUID();
    const input = { id, title: "Harz-Wochenende", firstDay: "2027-05-08", dayCount: 2, me: { id: me, name: "Kim", look: LOOK } };
    assert.equal((await outings.create(kim, input)).revision, 1);
    assert.equal((await outings.create(kim, input)).revision, 1, "asking twice creates one outing");
    await assert.rejects(() => outings.create(eve, input), { code: "not_found" });

    // The tour arrives with its route or not at all.
    const put = { type: "tour.put", tour: { id: route, day: 1, isFixed: false, startMinutes: 600, meetingMinutes: 585, meetingPlace: "Marktplatz", summary } };
    let state = await outings.sync(kim, { id, changes: [put, { type: "member.put", member: { id: ben, name: "Ben", look: LOOK } }] });
    assert.deepEqual([state.tours.length, state.members.length], [0, 2]);
    state = await outings.sync(kim, { id, changes: [put, { type: "vote", tour: route, member: me, on: true }], routes: { [route]: "Um91dGU=" } });
    assert.deepEqual(state.tours[0].votes, [me]);

    // Nothing readable reaches the database.
    const stored = JSON.stringify((await admin.query("SELECT * FROM trailmind_app.shared_outings o JOIN trailmind_app.shared_outing_routes r USING (outing_id)")).rows);
    for (const word of ["Harz", "Kim", "Ben", "Marktplatz", "Um91dGU="]) assert.equal(stored.includes(word), false, word);

    // Strangers see nothing.
    for (const attempt of [() => outings.sync(eve, { id }), () => outings.route(eve, { id, routeID: route }), () => outings.invitation(eve, { id, action: "current" }), () => outings.leave(eve, id), () => outings.remove(eve, id)]) {
      await assert.rejects(attempt, { code: "not_found" });
    }
    assert.deepEqual(await outings.list(eve), []);

    const invite = await outings.invitation(kim, { id, action: "current" });
    assert.equal((await outings.invitation(kim, { id, action: "current" })).token, invite.token, "the link stays the same");
    const preview = await outings.preview(invite.token);
    assert.deepEqual([preview.title, preview.people, preview.tours.length], ["Harz-Wochenende", 2, 1]);
    assert.equal(JSON.stringify(preview).includes("Marktplatz"), false);
    const invited = await outings.invited(mia, invite.token);
    assert.deepEqual([invited.isMember, invited.guests.map((guest) => guest.name)], [false, ["Ben"]]);

    // Two people at once: nothing gets lost.
    const joined = await outings.join(mia, { token: invite.token, name: "Mia", look: LOOK });
    assert.equal((await outings.join(mia, { token: invite.token, name: "Mia", look: LOOK })).members.length, 3, "joining twice adds one person");
    const vote = (member) => ({ type: "vote", tour: route, member, on: true });
    await Promise.all([...Array(6)].flatMap(() => [outings.sync(kim, { id, changes: [vote(me)] }), outings.sync(mia, { id, changes: [vote(joined.me)] })]));
    state = await outings.sync(mia, { id });
    assert.deepEqual([...state.tours[0].votes].sort(), [me, joined.me].sort());
    assert.equal(await outings.route(mia, { id, routeID: route }), "Um91dGU=");
    // Somebody adjusts the tour: the others see that there is a new path, and votes stay.
    const version = state => state.tours[0].routeVersion;
    const known = await outings.sync(mia, { id });
    const adjusted = await outings.sync(mia, { id, changes: [put], routes: { [route]: "TmV1" } });
    assert.equal(version(adjusted), version(known) + 1);
    assert.deepEqual(adjusted.tours[0].votes, known.tours[0].votes);
    assert.equal(await outings.route(kim, { id, routeID: route }), "TmV1");
    assert.equal(version(await outings.sync(kim, { id, changes: [put] })), version(adjusted));
    assert.equal((await outings.list(mia))[0].isOwner, false);

    // Only the owner ends or renews the link.
    assert.equal((await outings.invitation(mia, { id, action: "current" })).token, invite.token);
    await assert.rejects(() => outings.invitation(mia, { id, action: "off" }), { code: "forbidden" });
    const renewed = await outings.invitation(kim, { id, action: "renew" });
    await assert.rejects(() => outings.preview(invite.token), { code: "invitation_ended" });
    clock += 31 * 86_400_000;
    await assert.rejects(() => outings.preview(renewed.token), { code: "invitation_ended" });
    clock -= 31 * 86_400_000;

    // Somebody who was taken out cannot come back with the old link.
    state = await outings.sync(kim, { id, changes: [{ type: "member.remove", id: joined.me }] });
    assert.equal(state.isInviting, false);
    await assert.rejects(() => outings.sync(mia, { id }), { code: "not_found" });
    await assert.rejects(() => outings.join(mia, { token: renewed.token, name: "Mia", look: LOOK }), { code: "invitation_ended" });

    // The owner's account goes: Mia, who took Ben's place, looks after the outing from now on.
    const next = await outings.invitation(kim, { id, action: "current" });
    assert.equal((await outings.join(mia, { token: next.token, name: "Mia", look: LOOK, guest: ben })).me, ben);
    await accounts.deleteAccountData(kim);
    state = (await outings.list(mia))[0];
    assert.deepEqual([state.isOwner, state.members.map((member) => member.name), state.tours[0].votes], [true, ["Mia"], []]);

    // Removing a tour removes its route; the last person leaving removes everything.
    await outings.sync(mia, { id, changes: [{ type: "tour.remove", id: route }] });
    await assert.rejects(() => outings.route(mia, { id, routeID: route }), { code: "not_found" });
    await outings.leave(mia, id);
    for (const table of ["shared_outings", "shared_outing_members", "shared_outing_routes"]) {
      assert.equal((await admin.query(`SELECT count(*)::int AS count FROM trailmind_app.${table}`)).rows[0].count, 0, table);
    }

    // The owner can end an outing for everybody, and forgotten ones expire.
    const old = randomUUID();
    await outings.create(mia, { ...input, id: old, me: { ...input.me, id: randomUUID() } });
    await admin.query("UPDATE trailmind_app.shared_outings SET updated_at = now() - interval '401 days'");
    const fresh = randomUUID();
    await outings.create(mia, { ...input, id: fresh, me: { ...input.me, id: randomUUID() } });
    assert.deepEqual((await outings.list(mia)).map((outing) => outing.id), [fresh]);
    await outings.remove(mia, fresh);
    assert.deepEqual(await outings.list(mia), []);
  } finally {
    await Promise.all([admin, operator, runtime].filter(Boolean).map((pool) => pool.end()));
  }
});
