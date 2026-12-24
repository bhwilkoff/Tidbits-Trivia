import { parseState, loopbackUrl } from './state.js';
import { emailToKey, verifySignature, mapEvent } from './entitlements.js';
import { adminConfigured, writeEntitlement, writeEmailOwner, sweepEmailOwners } from './admin.js';
import { verifyIdToken, verifiedEmail } from './identity.js';

/**
 * tidbits-auth — the HTTPS bounce that makes "Sign in with Apple" possible on Windows.
 * See docs/APPLE-SIGNIN-WINDOWS.md.
 *
 * WHY THIS EXISTS: Apple's redirect_uri "must use the HTTPS protocool, include a domain
 * name, can't be an IP address or localhost" (Apple's own docs, typo theirs), so the
 * RFC-8252 loopback pattern the Google flow uses is not available. And because we request
 * scopes (name/email), Apple uses response_mode=form_post — an HTTP POST — which a static
 * host cannot receive (GitHub Pages answers 405; Firebase Hosting needs the paid Blaze
 * plan to serve anything dynamic). So a tiny dynamic HTTPS endpoint is unavoidable; Apple
 * itself documents this bounce pattern for platforms without a native SDK.
 *
 * WHAT IT DOES: absorbs Apple's POST and 302s the browser to the desktop app's loopback
 * listener, which is a top-level NAVIGATION (allowed) and never a fetch (which browsers
 * would block as mixed content / private-network access).
 *
 * WHAT IT DELIBERATELY IS NOT: it holds NO secrets and keeps NO state. The app asks Apple
 * for `response_type=code id_token`, so the id_token arrives directly in the form_post —
 * we never exchange the code, so we never need Apple's .p8 client-secret JWT, and the
 * Apple private key never has to ship inside a desktop binary. This mirrors the Google
 * flow's no-client-secret property (PKCE is the proof there; the nonce is here).
 */

const SECURITY_HEADERS = {
  'content-type': 'text/html; charset=utf-8',
  'cache-control': 'no-store',
  'referrer-policy': 'no-referrer',
  'x-content-type-options': 'nosniff',
};

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    switch (url.pathname) {
      case '/apple/callback':       return appleCallback(request);
      case '/entitlements/webhook': return entitlementsWebhook(request, env);
      case '/identity/claim':       return claimEmail(request, env);
      case '/health':               return new Response('ok', { headers: { 'cache-control': 'no-store' } });
      default:                      return new Response('Not found', { status: 404 });
    }
  },

  async scheduled(_event, env) {
    if (!adminConfigured(env)) return;
    const { found, removed } = await sweepEmailOwners(env);
    if (found) console.log(`email owners: ${found} did not match, ${removed} removed`);
  },
};

const CORS = { 'access-control-allow-origin': '*', 'cache-control': 'no-store' };

/**
 * A signed-in player claims their email key. The body is their Firebase ID token and nothing
 * else: the email and the key both come from the verified token, never from the caller.
 */
async function claimEmail(request, env) {
  if (request.method !== 'POST') return new Response('Method not allowed', { status: 405, headers: CORS });
  if (!adminConfigured(env)) return new Response('not configured', { status: 503, headers: CORS });
  try {
    const token = (await request.text()).slice(0, 8192);
    const claims = await verifyIdToken(token, env.FIREBASE_PROJECT_ID);
    if (!claims) return new Response('bad token', { status: 401, headers: CORS });
    const email = verifiedEmail(claims);
    if (!email) return new Response('no verified email', { status: 403, headers: CORS });
    await writeEmailOwner(env, await emailToKey(email), email);
    return new Response('ok', { headers: CORS });
  } catch (e) {
    console.error('claim failed', e.message);
    return new Response('try again', { status: 503, headers: CORS });
  }
}

/**
 * The Merchant-of-Record purchase webhook (MONETIZATION §7). Verifies the MoR signature,
 * maps the event to a Club grant/revoke, and writes entitlements/{sha256(email)} as admin.
 * Idempotent: the same event replayed just rewrites the same record.
 *
 * Status codes are chosen for MoR retry behavior: 401 (bad signature) and 200 (accepted /
 * ignored) are terminal; 503 (not yet configured, or a transient write failure) tells the
 * MoR to retry — so no purchase is lost if the owner sets the secrets after a webhook fires.
 */
async function entitlementsWebhook(request, env) {
  if (request.method !== 'POST') return new Response('Method not allowed', { status: 405 });

  const secret = env && env.LEMONSQUEEZY_WEBHOOK_SECRET;
  if (!secret || !adminConfigured(env)) {
    return new Response('entitlement webhook not configured yet', { status: 503 });
  }

  const rawBody = await request.text();      // RAW bytes — a re-serialized body won't match the HMAC
  const sig = request.headers.get('X-Signature');
  if (!(await verifySignature(rawBody, sig, secret))) {
    return new Response('bad signature', { status: 401 });
  }

  let event;
  try { event = JSON.parse(rawBody); } catch { return new Response('bad json', { status: 400 }); }

  const decision = mapEvent(event);
  if (!decision) return new Response('ignored', { status: 200 });   // not purchase-relevant

  try {
    const key = await emailToKey(decision.email);
    await writeEntitlement(env, key, decision);
    return new Response('ok', { status: 200, headers: { 'cache-control': 'no-store' } });
  } catch (e) {
    return new Response(`write failed: ${e.message}`, { status: 503 });   // retryable
  }
}

async function appleCallback(request) {
  // Apple form_posts here. Anything else is not Apple.
  if (request.method !== 'POST') {
    return page(405, 'Method not allowed', 'This endpoint only accepts the sign-in redirect from Apple.');
  }

  let form;
  try { form = await request.formData(); }
  catch { return page(400, "Sign-in didn't complete", 'The response from Apple could not be read. Please try again from the app.'); }

  // Fail closed on a malformed/absent state — this is the open-redirect guard.
  const parsed = parseState(form.get('state'));
  if (!parsed) {
    return page(400, "Sign-in didn't complete", 'That sign-in link was not valid. Please start again from Tidbits Trivia.');
  }

  // Hand everything useful back to the app. `user` (the display name) is Apple's
  // first-authorization-only payload; the email travels inside the id_token every time.
  const destination = loopbackUrl(parsed.port, {
    id_token: form.get('id_token'),
    code:     form.get('code'),
    error:    form.get('error'),
    user:     form.get('user'),
    state:    parsed.nonce,          // the app compares this half; the port never returns
  });

  // A 302 navigation — NOT a fetch. Browsers permit an HTTPS page to navigate to a
  // loopback URL (the Google flow already relies on exactly this hop in production).
  return new Response(null, { status: 302, headers: { location: destination, 'cache-control': 'no-store' } });
}

/** A plain, honest page for the failure paths. No tracking, no third-party anything. */
function page(status, title, body) {
  const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  return new Response(
    `<!doctype html><meta charset=utf-8><title>${esc(title)}</title>` +
    `<body style="font-family:system-ui;background:#FBF3E4;color:#1A1714;display:flex;` +
    `align-items:center;justify-content:center;height:100vh;margin:0">` +
    `<div style="text-align:center;max-width:26rem;padding:2rem">` +
    `<h1 style="font-size:1.5rem;margin:0 0 .5rem">${esc(title)}</h1>` +
    `<p style="opacity:.7;margin:0">${esc(body)}</p></div>`,
    { status, headers: SECURITY_HEADERS },
  );
}
