import { createPrivateKey, sign } from "node:crypto";

const APPLE_AUDIENCE = "https://appleid.apple.com";
const LIFETIME_SECONDS = 600;
const RENEW_BEFORE_SECONDS = 60;

/** Signs Apple's short-lived client secret on demand from the developer's
 * "Sign in with Apple" key. A stored secret would expire after at most six
 * months and silently end every sign-in, so none is ever configured. */
export function createAppleClientSecretProvider({ teamID, keyID, clientID, privateKey, now = () => Math.floor(Date.now() / 1000) } = {}) {
  for (const value of [teamID, keyID]) {
    if (!/^[A-Z0-9]{10}$/.test(value ?? "")) throw new Error("Apple team ID and key ID must have ten characters.");
  }
  if (typeof clientID !== "string" || !clientID) throw new Error("Apple client ID is required.");
  let key;
  try { key = createPrivateKey(privateKey); } catch { throw new Error("Apple sign-in key is invalid."); }
  if (key.asymmetricKeyType !== "ec" || key.asymmetricKeyDetails?.namedCurve !== "prime256v1") {
    throw new Error("Apple sign-in key is invalid.");
  }
  let cached;
  let expiresAt = 0;
  return () => {
    const issuedAt = now();
    if (cached && issuedAt < expiresAt - RENEW_BEFORE_SECONDS) return cached;
    const expiry = issuedAt + LIFETIME_SECONDS;
    const content = [
      { alg: "ES256", kid: keyID },
      { iss: teamID, iat: issuedAt, exp: expiry, aud: APPLE_AUDIENCE, sub: clientID }
    ].map((part) => Buffer.from(JSON.stringify(part)).toString("base64url")).join(".");
    const signature = sign("sha256", Buffer.from(content), { key, dsaEncoding: "ieee-p1363" });
    cached = `${content}.${signature.toString("base64url")}`;
    expiresAt = expiry;
    return cached;
  };
}
