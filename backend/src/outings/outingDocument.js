/** What a shared outing may contain, and what each person may change in it.
 *
 * Pure functions: the repository says who is asking and stores the result.
 * A malformed request throws `invalid_request`. A change that arrives too late
 * or that this person may not make is skipped, because the answer always
 * carries the current state and the app takes that over. */
export const OUTING_LIMITS = Object.freeze({
  title: 60, name: 40, place: 80, label: 40, tourTitle: 120,
  days: 14, members: 13, tours: 30, things: 24, changes: 120
});

export function createDocument(input) {
  const document = {
    v: 1, title: text(input?.title, OUTING_LIMITS.title), firstDay: null, dayCount: 1,
    members: [person(input?.me)], tours: [], things: [], invite: null
  };
  return setDetails(document, input);
}

/** `accounts` holds the member IDs that belong to a signed-in person. Everybody
 * else is a guest that somebody wrote down, and anybody may look after them. */
export function applyChanges(original, changes, { memberID, accounts, isOwner }) {
  if (!Array.isArray(changes) || changes.length > OUTING_LIMITS.changes) throw invalid();
  const document = structuredClone(original);
  const removedAccounts = new Set();
  const mayActFor = id => id === memberID || (find(document.members, id) && !accounts.has(id));
  for (const change of changes) {
    switch (change?.type) {
      case "details": Object.assign(document, setDetails(document, change)); break;
      case "member.put": {
        const next = person(change.member);
        const index = document.members.findIndex(member => member.id === next.id);
        if (index >= 0) { if (mayActFor(next.id)) document.members[index] = next; }
        else if (!accounts.has(next.id) && document.members.length < OUTING_LIMITS.members) document.members.push(next);
        break;
      }
      case "member.remove": {
        const id = uuid(change.id);
        // Leaving is its own request, so nobody removes themselves by accident.
        if (id === memberID || !find(document.members, id) || (accounts.has(id) && !isOwner)) break;
        if (accounts.has(id)) removedAccounts.add(id);
        removeMember(document, id);
        break;
      }
      case "tour.put": {
        const next = tour(change.tour, document.dayCount);
        const index = document.tours.findIndex(item => item.id === next.id);
        if (index >= 0) document.tours[index] = { ...next, summary: next.summary ?? document.tours[index].summary, votes: document.tours[index].votes, routeVersion: document.tours[index].routeVersion };
        else if (document.tours.length < OUTING_LIMITS.tours) document.tours.push(next);
        break;
      }
      case "tour.remove": { const id = uuid(change.id); document.tours = document.tours.filter(item => item.id !== id); break; }
      case "vote": {
        const target = find(document.tours, uuid(change.tour)); const voter = uuid(change.member);
        if (!target || !mayActFor(voter)) break;
        target.votes = target.votes.filter(id => id !== voter);
        if (flag(change.on)) target.votes.push(voter);
        break;
      }
      case "thing.put": {
        const next = thing(change.thing);
        const index = document.things.findIndex(item => item.id === next.id);
        if (index >= 0) document.things[index] = { ...next, bringer: document.things[index].bringer };
        else if (document.things.length < OUTING_LIMITS.things) document.things.push(next);
        break;
      }
      case "thing.remove": { const id = uuid(change.id); document.things = document.things.filter(item => item.id !== id); break; }
      case "bring": {
        const target = find(document.things, uuid(change.thing));
        const bringer = change.member == null ? null : uuid(change.member);
        // Nobody hands a job to somebody who can answer for themselves, or takes theirs away.
        if (!target || (target.bringer && !mayActFor(target.bringer)) || (bringer && !mayActFor(bringer))) break;
        target.bringer = bringer;
        break;
      }
      default: throw invalid();
    }
  }
  return { document, removedAccounts: [...removedAccounts] };
}

/** The path of a tour is new, so every app fetches it again. */
export function countRoute(document, id) {
  const target = find(document.tours, id);
  if (target) target.routeVersion += 1;
}

/** Takes somebody out, with every trace of what they said. */
export function removeMember(document, id) {
  document.members = document.members.filter(member => member.id !== id);
  for (const item of document.tours) item.votes = item.votes.filter(voter => voter !== id);
  for (const item of document.things) if (item.bringer === id) item.bringer = null;
}

/** Adds a person who followed the invitation, or lets them take the place somebody kept for them. */
export function join(original, { memberID, name, look, guest }, accounts) {
  const document = structuredClone(original);
  const kept = guest == null ? undefined : find(document.members, uuid(guest));
  if (kept && !accounts.has(kept.id)) {
    Object.assign(kept, person({ id: kept.id, name, look }));
    return { document, memberID: kept.id };
  }
  if (document.members.length >= OUTING_LIMITS.members) throw coded("outing_full");
  document.members.push(person({ id: memberID, name, look }));
  return { document, memberID };
}

/** What a member's app gets to see. */
export function memberView({ id, revision, document, memberID, members }) {
  const roles = new Map(members.map(member => [member.member_id, member.role]));
  return {
    id, revision, me: memberID, isOwner: roles.get(memberID) === "owner", isInviting: Boolean(document.invite),
    title: document.title, firstDay: document.firstDay, dayCount: document.dayCount,
    members: document.members.map(member => ({ ...member, hasAccount: roles.has(member.id), isOwner: roles.get(member.id) === "owner" })),
    tours: document.tours.map(({ summary, ...item }) => item),
    things: document.things
  };
}

/** What the invitation shows before somebody joins: no names and no meeting point. */
export function invitationView(document) {
  return {
    title: document.title, firstDay: document.firstDay, dayCount: document.dayCount, people: document.members.length,
    tours: document.tours.filter(item => item.summary).map(({ day, isFixed, startMinutes, summary }) => ({ day, isFixed, startMinutes, ...summary }))
  };
}

export function uuid(value) {
  if (typeof value !== "string" || !/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(value)) throw invalid();
  return value.toLowerCase();
}

export function coded(code) { return Object.assign(new Error(code), { code }); }

function setDetails(document, input) {
  const dayCount = whole(input.dayCount, 1, OUTING_LIMITS.days);
  return {
    ...document, title: text(input.title, OUTING_LIMITS.title), firstDay: day(input.firstDay), dayCount,
    tours: document.tours.map(item => ({ ...item, day: Math.min(item.day, dayCount - 1) }))
  };
}

function person(input) {
  return { id: uuid(input?.id), name: text(input.name, OUTING_LIMITS.name), look: look(input.look) };
}

function look(input) {
  const part = value => {
    if (value == null) return null;
    if (typeof value !== "string" || !/^[a-z][a-z-]{1,23}$/.test(value)) throw invalid();
    return value;
  };
  return { color: part(input?.color) ?? "meadow", headwear: part(input?.headwear), outfit: part(input?.outfit), companion: part(input?.companion) };
}

function tour(input, dayCount) {
  return {
    id: uuid(input?.id), day: Math.min(whole(input.day, 0, OUTING_LIMITS.days - 1), dayCount - 1), isFixed: flag(input.isFixed),
    startMinutes: minutes(input.startMinutes), meetingMinutes: minutes(input.meetingMinutes),
    meetingPlace: input.meetingPlace == null ? null : text(input.meetingPlace, OUTING_LIMITS.place),
    summary: summary(input.summary), votes: [], routeVersion: 0
  };
}

function summary(input) {
  if (input == null) return null;
  return {
    title: text(input.title, OUTING_LIMITS.tourTitle), distanceMeters: whole(input.distanceMeters, 0, 1_000_000),
    durationSeconds: whole(input.durationSeconds, 0, 10_000_000), ascentMeters: whole(input.ascentMeters, 0, 50_000)
  };
}

function thing(input) {
  const id = uuid(input?.id);
  if (input.kind == null) return { id, kind: null, label: text(input.label, OUTING_LIMITS.label), bringer: null };
  if (typeof input.kind !== "string" || !/^[a-z]{2,16}$/.test(input.kind)) throw invalid();
  return { id, kind: input.kind, label: null, bringer: null };
}

/** The app counts visible characters. One of them can take several code points, so this limit is wider. */
function text(value, limit) {
  if (typeof value !== "string") throw invalid();
  const clean = value.replace(/\p{Cc}+/gu, " ").trim();
  if (!clean || [...clean].length > limit * 8) throw invalid();
  return clean;
}

function day(value) {
  if (value == null) return null;
  if (typeof value !== "string" || !/^20\d\d-\d\d-\d\d$/.test(value)) throw invalid();
  const date = new Date(`${value}T00:00:00Z`);
  if (Number.isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== value) throw invalid();
  return value;
}

function minutes(value) { return value == null ? null : whole(value, 0, 1_439); }
function whole(value, least, most) { if (!Number.isInteger(value) || value < least || value > most) throw invalid(); return value; }
function flag(value) { if (typeof value !== "boolean") throw invalid(); return value; }
function find(items, id) { return items.find(item => item.id === id); }
function invalid() { return coded("invalid_request"); }
