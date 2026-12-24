// Who owns an email key (docs/PLAYER-IDENTITY-CONTRACT.md). `emailOwners/{sha256(email)}`
// opens a player's profile, and the database rules cannot compute a hash, so this Worker
// settles it: it checks the player's sign-in token, computes the key itself, and writes
// the owner as admin. A timer removes any entry whose key is not its email's.

import { emailToKey } from './entitlements.js';

const JWKS_URL = 'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com';
const SKEW_S = 60;

const bytes = (b64url) => Uint8Array.from(atob(b64url.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0));
const json = (part) => JSON.parse(new TextDecoder().decode(bytes(part)));

/** The claims of a genuine, current Firebase ID token for `projectId`, or null. */
export async function verifyIdToken(token, projectId, nowMs = Date.now()) {
  const parts = String(token || '').split('.');
  if (parts.length !== 3 || !projectId) return null;
  let header, claims, sig;
  try { header = json(parts[0]); claims = json(parts[1]); sig = bytes(parts[2]); } catch { return null; }

  const now = nowMs / 1000;
  if (header.alg !== 'RS256' || !header.kid) return null;
  if (claims.aud !== projectId || claims.iss !== `https://securetoken.google.com/${projectId}`) return null;
  if (!claims.sub || !(claims.exp > now) || !(claims.iat <= now + SKEW_S)) return null;

  const resp = await fetch(JWKS_URL, { cf: { cacheTtl: 3600, cacheEverything: true } });
  if (!resp.ok) throw new Error(`keys ${resp.status}`);
  const jwk = (await resp.json()).keys.find((k) => k.kid === header.kid);
  if (!jwk) return null;
  const algorithm = { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' };
  const key = await crypto.subtle.importKey('jwk', { kty: jwk.kty, n: jwk.n, e: jwk.e }, algorithm, false, ['verify']);
  const good = await crypto.subtle.verify(algorithm, key, sig, new TextEncoder().encode(`${parts[0]}.${parts[1]}`));
  return good ? claims : null;
}

/** The email these claims prove, or null. */
export function verifiedEmail(claims) {
  return claims?.email_verified === true && typeof claims.email === 'string' && claims.email ? claims.email : null;
}

/** The keys in `owners` that are not the hash of the email stored under them. */
export async function falseOwners(owners) {
  const out = [];
  for (const [key, email] of Object.entries(owners || {})) {
    if (typeof email !== 'string' || (await emailToKey(email)) !== key) out.push(key);
  }
  return out;
}
