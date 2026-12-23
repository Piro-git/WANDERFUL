import { appleAuthorizationCodeExchanger, appleTokenRevoker, createAppleJwksProvider, createAppleSignInEndpoint } from "./appleSignIn.js";
import { createAppleClientSecretProvider } from "./appleClientSecret.js";
import { createAccountDataProtector, PostgresAccountSessionRepository, PostgresAppleAccountRepository } from "./postgresAccountRepository.js";

/** Builds the optional account lane only when every production dependency exists.
 * Callers must pass the least-privilege account pool; no fallback file or
 * in-memory store exists. */
export function createAppleAccountRuntime({ env = process.env, pool, deleteOwnedCloudData, fetchImpl = fetch } = {}) {
  if (env.APPLE_ACCOUNT_ENABLED !== "true") return undefined;
  const clientIDs = requiredList(env.APPLE_ACCOUNT_CLIENT_IDS);
  const clientID = required(env.APPLE_ACCOUNT_CLIENT_ID);
  if (!clientIDs.includes(clientID)) throw new Error("Apple account client ID is not an accepted audience.");
  const protector = createAccountDataProtector({ encryptionKey: env.APPLE_ACCOUNT_ENCRYPTION_KEY, subjectHashKey: env.APPLE_ACCOUNT_SUBJECT_HASH_KEY });
  const accounts = new PostgresAppleAccountRepository({ pool, protector, deleteOwnedCloudData });
  const sessions = new PostgresAccountSessionRepository({ pool, tokenHashKey: env.APPLE_ACCOUNT_SESSION_HASH_KEY });
  const clientSecret = createAppleClientSecretProvider({
    teamID: env.APPLE_ACCOUNT_TEAM_ID,
    keyID: env.APPLE_ACCOUNT_KEY_ID,
    clientID,
    privateKey: required(env.APPLE_ACCOUNT_PRIVATE_KEY)
  });
  const endpoint = createAppleSignInEndpoint({
    clientIDs,
    accounts,
    sessions,
    jwks: createAppleJwksProvider({ fetchImpl }),
    tokenExchange: appleAuthorizationCodeExchanger({ clientID, clientSecret, fetchImpl }),
    tokenRevoker: appleTokenRevoker({ clientID, clientSecret, fetchImpl })
  });
  return Object.freeze({ endpoint, accounts, sessions });
}
function required(value) { if (typeof value !== "string" || !value.trim()) throw new Error("Apple account configuration is incomplete."); return value; }
function requiredList(value) { const result = required(value).split(",").map(item => item.trim()).filter(Boolean); if (!result.length || new Set(result).size !== result.length) throw new Error("Apple account audiences are invalid."); return result; }
