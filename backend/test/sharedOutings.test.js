import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import test from "node:test";
import { applyChanges, createDocument, invitationView, join, memberView, OUTING_LIMITS } from "../src/outings/outingDocument.js";
import { createOutingsEndpoint } from "../src/outings/outingsEndpoint.js";

const LOOK = { color: "meadow", headwear: "scout-hat", outfit: null, companion: "bird" };
const me = randomUUID(); const mia = randomUUID(); const ben = randomUUID();
const summary = { title: "Runde am Berg", distanceMeters: 12_300, durationSeconds: 14_400, ascentMeters: 420 };
const tour = (id, more = {}) => ({ id, day: 0, isFixed: false, startMinutes: 600, meetingMinutes: null, meetingPlace: null, summary, ...more });
const base = () => createDocument({ title: "Wochenende", firstDay: "2027-05-08", dayCount: 2, me: { id: me, name: "Kim", look: LOOK } });
/** Mia is signed in, Ben was only written down. */
const group = () => applyChanges(base(), [
  { type: "member.put", member: { id: mia, name: "Mia", look: LOOK } }, { type: "member.put", member: { id: ben, name: "Ben", look: LOOK } }
], { memberID: me, accounts: new Set([me]), isOwner: true }).document;
const as = (memberID, document, changes) => applyChanges(document, changes, { memberID, accounts: new Set([me, mia]), isOwner: memberID === me }).document;

test("a new outing starts with its owner and clean details", () => {
  const document = createDocument({ title: "  Wochen\nende ", firstDay: null, dayCount: 1, me: { id: me.toUpperCase(), name: "Kim", look: { color: "fir" } } });
  assert.equal(document.title, "Wochen ende");
  assert.deepEqual(document.members, [{ id: me, name: "Kim", look: { color: "fir", headwear: null, outfit: null, companion: null } }]);
  for (const wrong of [{ title: " " }, { title: 3 }, { dayCount: 0 }, { dayCount: 15 }, { firstDay: "2027-02-30" }, { firstDay: "morgen" }, { me: { id: "x", name: "Kim" } }, { me: { id: me, name: "Kim", look: { color: "<b>" } } }]) {
    assert.throws(() => createDocument({ title: "A", firstDay: null, dayCount: 1, me: { id: me, name: "Kim", look: LOOK }, ...wrong }), { code: "invalid_request" }, JSON.stringify(wrong));
  }
});

test("everybody votes and brings things for themselves or for a guest, never for somebody else", () => {
  const route = randomUUID(); const pot = randomUUID();
  let document = as(me, group(), [{ type: "tour.put", tour: tour(route) }, { type: "thing.put", thing: { id: pot, kind: "pot" } }]);
  document = as(mia, document, [
    { type: "vote", tour: route, member: mia, on: true }, { type: "vote", tour: route, member: ben, on: true }, { type: "vote", tour: route, member: me, on: true },
    { type: "bring", thing: pot, member: mia }
  ]);
  assert.deepEqual(document.tours[0].votes, [mia, ben]);
  assert.equal(document.things[0].bringer, mia);
  document = as(me, document, [{ type: "bring", thing: pot, member: me }, { type: "vote", tour: route, member: mia, on: false }]);
  assert.equal(document.things[0].bringer, mia, "the owner cannot take Mia's job either");
  assert.deepEqual(document.tours[0].votes, [mia, ben]);
  // Sending the same vote twice counts once, and a repeated tour keeps its votes.
  document = as(mia, document, [{ type: "vote", tour: route, member: mia, on: true }, { type: "tour.put", tour: tour(route, { isFixed: true, summary: null }) }]);
  assert.deepEqual(document.tours[0].votes, [ben, mia]);
  assert.equal(document.tours[0].isFixed, true);
  assert.deepEqual(document.tours[0].summary, summary);
});

test("only the owner takes out signed-in people, and nothing of them stays", () => {
  const route = randomUUID(); const pot = randomUUID();
  const document = as(mia, as(me, group(), [{ type: "tour.put", tour: tour(route) }, { type: "thing.put", thing: { id: pot, label: "Kaffeemühle" } }]), [
    { type: "vote", tour: route, member: mia, on: true }, { type: "bring", thing: pot, member: mia }, { type: "member.remove", id: me }, { type: "member.put", member: { id: me, name: "Nein", look: LOOK } }
  ]);
  assert.deepEqual(document.members.map(member => member.name), ["Kim", "Mia", "Ben"]);
  const result = applyChanges(document, [{ type: "member.remove", id: mia }], { memberID: me, accounts: new Set([me, mia]), isOwner: true });
  assert.deepEqual(result.removedAccounts, [mia]);
  assert.equal(JSON.stringify(result.document).includes(mia), false);
  assert.equal(result.document.things[0].bringer, null);
});

test("late changes are skipped, broken ones are refused, and limits hold", () => {
  const document = group();
  assert.deepEqual(as(me, document, [
    { type: "vote", tour: randomUUID(), member: me, on: true }, { type: "tour.remove", id: randomUUID() }, { type: "bring", thing: randomUUID(), member: null }
  ]), document);
  for (const change of [{ type: "unknown" }, null, { type: "vote", tour: "x", member: me, on: true }, { type: "tour.put", tour: tour(randomUUID(), { startMinutes: 1440 }) },
    { type: "tour.put", tour: tour(randomUUID(), { summary: { ...summary, distanceMeters: -1 } }) }, { type: "thing.put", thing: { id: randomUUID(), label: "" } }]) {
    assert.throws(() => as(me, document, [change]), { code: "invalid_request" }, JSON.stringify(change));
  }
  assert.throws(() => as(me, document, Array(OUTING_LIMITS.changes + 1).fill({ type: "tour.remove", id: randomUUID() })), { code: "invalid_request" });
  const many = Array.from({ length: 40 }, () => ({ type: "tour.put", tour: tour(randomUUID()) }));
  assert.equal(as(me, document, many).tours.length, OUTING_LIMITS.tours);
  // A shorter outing keeps its tours on its last day.
  const long = as(me, document, [{ type: "tour.put", tour: tour(randomUUID(), { day: 1 }) }]);
  assert.equal(as(me, long, [{ type: "details", title: "Kurz", firstDay: null, dayCount: 1 }]).tours[0].day, 0);
});

test("somebody who joins can take the place that was kept for them", () => {
  const accounts = new Set([me, mia]);
  const taken = join(group(), { memberID: randomUUID(), name: "Benno", look: LOOK, guest: ben }, accounts);
  assert.equal(taken.memberID, ben);
  assert.deepEqual(taken.document.members.map(member => member.name), ["Kim", "Mia", "Benno"]);
  const other = join(group(), { memberID: ben.replace(/^./, "0"), name: "Ada", look: LOOK, guest: mia }, accounts);
  assert.equal(other.document.members.length, 4, "a signed-in person cannot be replaced");
  let full = group();
  while (full.members.length < OUTING_LIMITS.members) full = join(full, { memberID: randomUUID(), name: "X", look: LOOK }, accounts).document;
  assert.throws(() => join(full, { memberID: randomUUID(), name: "X", look: LOOK }, accounts), { code: "outing_full" });
});

test("the invitation names no people and no meeting point", () => {
  const route = randomUUID();
  const document = as(me, group(), [{ type: "tour.put", tour: tour(route, { meetingPlace: "Marktplatz 3", meetingMinutes: 540 }) }]);
  const invitation = invitationView(document);
  assert.deepEqual(invitation, { title: "Wochenende", firstDay: "2027-05-08", dayCount: 2, people: 3, tours: [{ day: 0, isFixed: false, startMinutes: 600, ...summary }] });
  const view = memberView({ id: route, revision: 4, document, memberID: mia, members: [{ member_id: me, role: "owner" }, { member_id: mia, role: "member" }] });
  assert.equal(view.isOwner, false);
  assert.deepEqual(view.members.map(({ hasAccount, isOwner }) => [hasAccount, isOwner]), [[true, true], [true, false], [false, false]]);
  assert.equal(view.tours[0].meetingPlace, "Marktplatz 3");
  assert.equal("summary" in view.tours[0], false);
});

test("the endpoint needs a session for everything but the invitation preview", async () => {
  const calls = [];
  const outings = new Proxy({}, { get: (_, name) => async (...input) => { calls.push([name, ...input]); if (input[1] === "gone") throw Object.assign(new Error(), { code: "not_found" }); return name === "invitation" ? { token: "t", expiresAt: 0 } : { seen: name }; } });
  const sessions = { require: async value => { if (value !== "Bearer ok") throw Object.assign(new Error(), { code: "unauthorized" }); return { accountID: "account" }; } };
  const endpoint = createOutingsEndpoint({ outings, sessions });
  const ask = (action, body = {}, authorization = "Bearer ok") => endpoint(`/api/account/outings/${action}`, body, { headers: { authorization } });
  assert.deepEqual(await ask("preview", { token: "t" }, undefined), { statusCode: 200, payload: { invitation: { seen: "preview" } } });
  for (const action of ["list", "create", "sync", "route", "invitation", "invited", "join", "leave", "delete"]) {
    assert.equal((await ask(action, {}, "Bearer no")).statusCode, 401, action);
    assert.equal((await ask(action)).statusCode, 200, action);
  }
  assert.equal(calls.filter(([name]) => name !== "preview").every(([, account]) => account === "account"), true);
  assert.equal((await ask("leave", { id: "gone" })).statusCode, 404);
  for (const action of ["", "toString", "list/x"]) assert.equal((await ask(action)).statusCode, 404, action);
});

/** The same request is part of the app's tests (`TrailMindTests/SharedOutingTests.swift`). */
test("what the app sends is what the rules understand", () => {
  const [route, pot] = ["AAAAAAAA-1111-4111-8111-111111111111", "CCCCCCCC-3333-4333-8333-333333333333"];
  const member = me.toUpperCase();
  const document = as(me, group(), [
    { type: "details", title: "Harz", firstDay: "2027-05-08", dayCount: 2 },
    { type: "member.put", member: { id: "BBBBBBBB-2222-4222-8222-222222222222", name: "Ben", look: { color: "meadow", outfit: "neckerchief", companion: "bird" } } },
    { type: "tour.put", tour: { id: route, day: 1, isFixed: false, startMinutes: 600, meetingPlace: "Marktplatz", summary } },
    { type: "vote", tour: route, member, on: true },
    { type: "thing.put", thing: { id: pot, kind: "pot" } },
    { type: "bring", thing: pot, member },
    { type: "bring", thing: pot }
  ]);
  assert.deepEqual(document.tours.map(({ summary, ...item }) => item), [{
    id: route.toLowerCase(), day: 1, isFixed: false, startMinutes: 600, meetingMinutes: null, meetingPlace: "Marktplatz", votes: [me], routeVersion: 0
  }]);
  assert.deepEqual(document.things.at(-1), { id: pot.toLowerCase(), kind: "pot", label: null, bringer: null });
  assert.deepEqual(document.members.at(-1).look, { color: "meadow", headwear: null, outfit: "neckerchief", companion: "bird" });
});
