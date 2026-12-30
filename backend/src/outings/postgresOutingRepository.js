import { createHmac, randomBytes, randomUUID } from "node:crypto";
import { applyChanges, coded, countRoute, createDocument, invitationView, join, memberView, removeMember, uuid } from "./outingDocument.js";

export const ROUTE_LIMIT_CHARACTERS = 1_200_000;
const OUTINGS_PER_ACCOUNT = 40;
const ROUTE_CHARACTERS_PER_OUTING = 12_000_000;
const INVITATION_DAYS = 30;
const RETENTION_DAYS = 400;

/** Shared outings. Everything people wrote, the routes and the invitation are encrypted
 * before SQL; the database knows only random IDs, who belongs to what, and when it changed.
 * Every read and change goes through the membership of the asking account. */
export class PostgresOutingRepository {
  constructor({ pool, protector, tokenHashKey, now = () => Date.now() } = {}) {
    if (!pool?.connect || !pool?.query || !protector || !tokenHashKey) throw new Error("A PostgreSQL pool, a protector and a token hash key are required.");
    Object.assign(this, { pool, protector, tokenHashKey, now });
  }

  /** `accountID` becomes the owner. Tours and people follow as changes. */
  async create(accountID, input) {
    const id = uuid(input?.id);
    const document = createDocument(input);
    const memberID = document.members[0].id;
    return this.#transaction(async client => {
      await client.query("DELETE FROM shared_outings WHERE updated_at < clock_timestamp() - make_interval(days => $1)", [RETENTION_DAYS]);
      await this.#requireRoom(client, accountID);
      const { rowCount } = await client.query(
        "INSERT INTO shared_outings (outing_id, document_ciphertext) VALUES ($1, $2) ON CONFLICT (outing_id) DO NOTHING", [id, this.#seal(document)]);
      // The same app asking twice after a lost answer gets what it created the first time.
      if (!rowCount) return this.#view(await this.#open(client, accountID, id));
      await client.query("INSERT INTO shared_outing_members (member_id, outing_id, account_id, role) VALUES ($1, $2, $3, 'owner')", [memberID, id, accountID]);
      return this.#view(await this.#open(client, accountID, id));
    });
  }

  async list(accountID) {
    const { rows } = await this.pool.query(
      `SELECT o.outing_id, o.revision, o.document_ciphertext, mine.member_id,
          (SELECT json_agg(json_build_object('member_id', m.member_id, 'role', m.role)) FROM shared_outing_members m WHERE m.outing_id = o.outing_id) AS members
       FROM shared_outing_members mine JOIN shared_outings o USING (outing_id)
       WHERE mine.account_id = $1 ORDER BY o.updated_at DESC`, [accountID]);
    return rows.map(row => memberView({ id: row.outing_id, revision: row.revision, document: this.#unseal(row.document_ciphertext), memberID: row.member_id, members: row.members }));
  }

  /** Takes over changes and answers with the current state. Without changes it only reads. */
  async sync(accountID, { id, changes = [], routes = {} }) {
    const payloads = routePayloads(routes);
    return this.#transaction(async client => {
      const outing = await this.#open(client, accountID, uuid(id));
      if (Array.isArray(changes) && !changes.length) return this.#view(outing);
      const before = new Set(outing.document.tours.map(tour => tour.id));
      const { document, removedAccounts } = applyChanges(outing.document, changes, {
        memberID: outing.memberID, isOwner: outing.role === "owner", accounts: new Set(outing.members.map(member => member.member_id))
      });
      // A new tour is worth nothing to the others without its route.
      document.tours = document.tours.filter(tour => before.has(tour.id) || payloads.has(tour.id));
      const tours = new Set(document.tours.map(tour => tour.id));
      for (const memberID of removedAccounts) await client.query("DELETE FROM shared_outing_members WHERE outing_id = $1 AND member_id = $2", [outing.id, memberID]);
      if (removedAccounts.length) {
        // Whoever was taken out still has the old link.
        document.invite = null;
        await client.query("UPDATE shared_outings SET invite_hash = NULL WHERE outing_id = $1", [outing.id]);
      }
      const gone = [...before].filter(tour => !tours.has(tour));
      if (gone.length) await client.query("DELETE FROM shared_outing_routes WHERE outing_id = $1 AND route_id = ANY($2::uuid[])", [outing.id, gone]);
      for (const [routeID, payload] of payloads) {
        if (!tours.has(routeID)) continue;
        countRoute(document, routeID);
        await client.query(
          `INSERT INTO shared_outing_routes (outing_id, route_id, payload_ciphertext) VALUES ($1, $2, $3)
           ON CONFLICT (outing_id, route_id) DO UPDATE SET payload_ciphertext = EXCLUDED.payload_ciphertext`, [outing.id, routeID, this.protector.encrypt(payload)]);
      }
      if (payloads.size) {
        const { rows } = await client.query("SELECT COALESCE(sum(length(payload_ciphertext)), 0)::bigint AS size FROM shared_outing_routes WHERE outing_id = $1", [outing.id]);
        if (Number(rows[0].size) > ROUTE_CHARACTERS_PER_OUTING) throw coded("outing_full");
      }
      await this.#save(client, outing.id, document);
      return this.#view(await this.#open(client, accountID, outing.id));
    });
  }

  async route(accountID, { id, routeID }) {
    const { rows } = await this.pool.query(
      `SELECT r.payload_ciphertext FROM shared_outing_routes r JOIN shared_outing_members m USING (outing_id)
       WHERE r.outing_id = $1 AND r.route_id = $2 AND m.account_id = $3`, [uuid(id), uuid(routeID), accountID]);
    if (!rows[0]) throw coded("not_found");
    return this.protector.decrypt(rows[0].payload_ciphertext);
  }

  /** `current` hands out the link that is in use, `renew` replaces it, `off` ends it.
   * Only the owner starts or ends an invitation; everybody may pass it on. */
  async invitation(accountID, { id, action }) {
    if (!["current", "renew", "off"].includes(action)) throw coded("invalid_request");
    return this.#transaction(async client => {
      const outing = await this.#open(client, accountID, uuid(id));
      const isOwner = outing.role === "owner";
      const invite = outing.document.invite;
      const isValid = invite && invite.expiresAt > this.now();
      if (action === "current" && (isValid || !isOwner)) return isValid ? invite : null;
      if (!isOwner) throw coded("forbidden");
      const next = action === "off" ? null : { token: randomBytes(24).toString("base64url"), expiresAt: this.now() + INVITATION_DAYS * 86_400_000 };
      await client.query("UPDATE shared_outings SET invite_hash = $2 WHERE outing_id = $1", [outing.id, next && this.#inviteHash(next.token)]);
      await this.#save(client, outing.id, { ...outing.document, invite: next });
      return next;
    });
  }

  async preview(token) { return invitationView((await this.#invited(this.pool, token)).document); }

  /** The same for somebody who is signed in, with the places that are kept for people. */
  async invited(accountID, token) {
    const { id, document, members } = await this.#invited(this.pool, token);
    const accounts = new Set(members.map(member => member.member_id));
    const isMember = members.some(member => member.account_id === accountID);
    return { ...invitationView(document), id, isMember, guests: document.members.filter(member => !accounts.has(member.id)) };
  }

  async join(accountID, { token, name, look, guest }) {
    return this.#transaction(async client => {
      const { id, document, members } = await this.#invited(client, token, { lock: true });
      if (!members.some(member => member.account_id === accountID)) {
        await this.#requireRoom(client, accountID);
        const joined = join(document, { memberID: randomUUID(), name, look, guest }, new Set(members.map(member => member.member_id)));
        await client.query("INSERT INTO shared_outing_members (member_id, outing_id, account_id, role) VALUES ($1, $2, $3, 'member')", [joined.memberID, id, accountID]);
        await this.#save(client, id, joined.document);
      }
      return this.#view(await this.#open(client, accountID, id));
    });
  }

  async leave(accountID, id) {
    return this.#transaction(async client => this.#leave(client, await this.#open(client, accountID, uuid(id))));
  }

  /** Ends the outing for everybody. */
  async remove(accountID, id) {
    const { rowCount } = await this.pool.query(
      "DELETE FROM shared_outings o USING shared_outing_members m WHERE o.outing_id = $1 AND m.outing_id = o.outing_id AND m.account_id = $2 AND m.role = 'owner'", [uuid(id), accountID]);
    if (!rowCount) throw coded("not_found");
  }

  /** Part of deleting an account, inside that transaction. */
  async leaveAll(client, accountID) {
    const { rows } = await client.query("SELECT outing_id FROM shared_outing_members WHERE account_id = $1 ORDER BY outing_id", [accountID]);
    for (const row of rows) await this.#leave(client, await this.#open(client, accountID, row.outing_id));
  }

  // MARK: Inside

  /** An outing without anybody signed in is deleted; otherwise the longest-standing member takes over. */
  async #leave(client, outing) {
    await client.query("DELETE FROM shared_outing_members WHERE outing_id = $1 AND member_id = $2", [outing.id, outing.memberID]);
    const others = outing.members.filter(member => member.member_id !== outing.memberID);
    if (!others.length) { await client.query("DELETE FROM shared_outings WHERE outing_id = $1", [outing.id]); return; }
    if (outing.role === "owner") await client.query("UPDATE shared_outing_members SET role = 'owner' WHERE outing_id = $1 AND member_id = $2", [outing.id, others[0].member_id]);
    removeMember(outing.document, outing.memberID);
    await this.#save(client, outing.id, outing.document);
  }

  /** Locks the outing for this change. Somebody else's outing looks like none at all. */
  async #open(client, accountID, id) {
    const { rows } = await client.query("SELECT revision, document_ciphertext FROM shared_outings WHERE outing_id = $1 FOR UPDATE", [id]);
    const members = rows[0] ? await this.#members(client, id) : [];
    const mine = members.find(member => member.account_id === accountID);
    if (!mine) throw coded("not_found");
    return { id, revision: rows[0].revision, document: this.#unseal(rows[0].document_ciphertext), memberID: mine.member_id, role: mine.role, members };
  }

  async #members(client, id) {
    return (await client.query("SELECT member_id, account_id, role FROM shared_outing_members WHERE outing_id = $1 ORDER BY joined_at, member_id", [id])).rows;
  }

  async #invited(client, token, { lock = false } = {}) {
    if (typeof token !== "string" || !/^[A-Za-z0-9_-]{32}$/.test(token)) throw coded("invitation_ended");
    const { rows } = await client.query(`SELECT outing_id, document_ciphertext FROM shared_outings WHERE invite_hash = $1${lock ? " FOR UPDATE" : ""}`, [this.#inviteHash(token)]);
    const document = rows[0] && this.#unseal(rows[0].document_ciphertext);
    if (!(document?.invite?.expiresAt > this.now())) throw coded("invitation_ended");
    return { id: rows[0].outing_id, document, members: await this.#members(client, rows[0].outing_id) };
  }

  async #requireRoom(client, accountID) {
    const { rows } = await client.query("SELECT count(*)::int AS count FROM shared_outing_members WHERE account_id = $1", [accountID]);
    if (rows[0].count >= OUTINGS_PER_ACCOUNT) throw coded("too_many_outings");
  }

  async #save(client, id, document) {
    await client.query("UPDATE shared_outings SET document_ciphertext = $2, revision = revision + 1, updated_at = clock_timestamp() WHERE outing_id = $1", [id, this.#seal(document)]);
  }

  async #transaction(work) {
    const client = await this.pool.connect();
    try {
      await client.query("BEGIN");
      const result = await work(client);
      await client.query("COMMIT");
      return result;
    } catch (error) { try { await client.query("ROLLBACK"); } catch {} throw error; }
    finally { client.release(); }
  }

  #view(outing) { return memberView(outing); }
  #seal(document) { return this.protector.encrypt(JSON.stringify(document)); }
  #unseal(value) { return JSON.parse(this.protector.decrypt(value)); }
  #inviteHash(token) { return createHmac("sha256", this.tokenHashKey).update(`outing-invitation:${token}`).digest("base64url"); }
}

/** The app packs a route itself. The service keeps it closed and hands it only to members. */
function routePayloads(routes) {
  if (!routes || typeof routes !== "object" || Array.isArray(routes)) throw coded("invalid_request");
  const payloads = new Map();
  for (const [id, payload] of Object.entries(routes)) {
    if (typeof payload !== "string" || !payload || payload.length > ROUTE_LIMIT_CHARACTERS || !/^[A-Za-z0-9+/]+={0,2}$/.test(payload)) throw coded("invalid_request");
    payloads.set(uuid(id), payload);
  }
  return payloads;
}
