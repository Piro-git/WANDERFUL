import { ROUTE_LIMIT_CHARACTERS } from "./postgresOutingRepository.js";

export const OUTINGS_PREFIX = "/api/account/outings/";
export const OUTINGS_BODY_LIMIT_BYTES = ROUTE_LIMIT_CHARACTERS + 64_000;
/** The only page that may ask from a browser, and only for the public view of an invitation. */
export const INVITATION_PAGE_ORIGIN = "https://getwanderful.app";
export const INVITATION_PREVIEW_PATH = `${OUTINGS_PREFIX}preview`;

const STATUS = Object.freeze({
  invalid_request: 400, unauthorized: 401, forbidden: 403, not_found: 404,
  invitation_ended: 410, outing_full: 409, too_many_outings: 409
});

/** Shared outings behind an account session. Only the invitation preview works without one:
 * whoever holds the 192-bit token was given the link. */
export function createOutingsEndpoint({ outings, sessions } = {}) {
  if (!outings || typeof sessions?.require !== "function") throw new Error("Outing and session repositories are required.");
  const actions = {
    list: async account => ({ outings: await outings.list(account) }),
    create: async (account, body) => ({ outing: await outings.create(account, body.outing) }),
    sync: async (account, body) => ({ outing: await outings.sync(account, body) }),
    route: async (account, body) => ({ route: await outings.route(account, body) }),
    invitation: async (account, body) => {
      const invite = await outings.invitation(account, body);
      return { token: invite?.token ?? null, expiresAt: invite ? new Date(invite.expiresAt).toISOString() : null };
    },
    invited: async (account, body) => ({ invitation: await outings.invited(account, body.token) }),
    join: async (account, body) => ({ outing: await outings.join(account, body) }),
    leave: async (account, body) => { await outings.leave(account, body.id); return { left: true }; },
    delete: async (account, body) => { await outings.remove(account, body.id); return { deleted: true }; }
  };
  return async function outingsEndpoint(path, body, { headers } = {}) {
    try {
      if (path === INVITATION_PREVIEW_PATH) return ok({ invitation: await outings.preview(body.token) });
      const action = path.slice(OUTINGS_PREFIX.length);
      if (!Object.hasOwn(actions, action)) return fail("not_found");
      const session = await sessions.require(headers?.authorization);
      return ok(await actions[action](session.accountID, body));
    } catch (error) {
      return Object.hasOwn(STATUS, error?.code ?? "") ? fail(error.code) : { statusCode: 503, payload: { error: { code: "outings_unavailable" } } };
    }
  };
}

function ok(payload) { return { statusCode: 200, payload }; }
function fail(code) { return { statusCode: STATUS[code], payload: { error: { code } } }; }
