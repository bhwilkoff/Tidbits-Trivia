// The pure, testable core of the Club entitlement webhook (docs/CLUB-MONETIZATION-BUILD.md,
// MONETIZATION §7). A Merchant-of-Record (Lemon Squeezy / Paddle) POSTs a purchase event to
// the Worker; the Worker verifies it and writes entitlements/{sha256(email)} via Firebase
// admin (the ONLY writer — clients are .write:false, R-MON-3).
//
// Everything here is a pure function so it unit-tests in Node's WebCrypto with no secrets
// and no network. The impure admin write lives in admin.js.
//
// MoR NOTE: the signature scheme + event field names below follow **Lemon Squeezy**
// (HMAC-SHA256 hex in `X-Signature`; payload `{meta:{event_name}, data:{attributes:{...}}}`).
// Paddle uses a different signature header and shape — swap `verifySignature`/`mapEvent` if
// the owner picks Paddle. The rest (emailToKey, the entitlement payload, the admin write) is
// MoR-agnostic.

/** sha256 hex of the normalized email — the same accountKey the identity spine uses. */
export async function emailToKey(email) {
  const norm = String(email || '').trim().toLowerCase();
  const buf = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(norm));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

/** Constant-time hex compare — never leak signature-match timing. */
function timingSafeEqualHex(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string' || a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

/**
 * Verify a Lemon-Squeezy-style HMAC-SHA256 signature over the RAW request body.
 * `rawBody` must be the exact bytes received (a re-serialized JSON will not match).
 * Fails closed on any missing input.
 */
export async function verifySignature(rawBody, signatureHeader, secret) {
  if (!rawBody || !signatureHeader || !secret) return false;
  const keyData = new TextEncoder().encode(secret);
  const key = await crypto.subtle.importKey(
    'raw', keyData, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const bytes = typeof rawBody === 'string' ? new TextEncoder().encode(rawBody) : rawBody;
  const mac = await crypto.subtle.sign('HMAC', key, bytes);
  const hex = [...new Uint8Array(mac)].map((b) => b.toString(16).padStart(2, '0')).join('');
  return timingSafeEqualHex(hex, String(signatureHeader).trim().toLowerCase());
}

/**
 * Map a MoR event to a decision: who (email), which purchase it is about, and grant or
 * revoke. Returns null when the event changes nothing (ignore it, ack 200).
 *
 * `scope` is 'lifetime' (Founding Member), 'subscription', or 'all' (a refund of an order
 * that names no product).
 *
 * @returns {{email:string, scope:string, grant:boolean, until:number|null, source:string} | null}
 */
export function mapEvent(event) {
  const name = event?.meta?.event_name;
  const attrs = event?.data?.attributes || {};
  const email = attrs.user_email || attrs.email || event?.meta?.custom_data?.email;
  if (!email || !name) return null;

  const ms = (iso) => (iso ? Date.parse(iso) : NaN);
  const decide = (scope, grant, until = null) => ({ email, scope, grant, until, source: 'web' });

  // Lemon Squeezy sends order_created for a subscription's first payment too, so only the
  // product says whether this order is a lifetime one.
  const item = attrs.first_order_item || {};
  const product = `${item.product_name || ''} ${item.variant_name || ''}`.trim();
  const lifetime = /founding|lifetime/i.test(product);

  if (name === 'order_created') {
    const paid = attrs.status === 'paid' || attrs.status === 'active';
    return paid && lifetime ? decide('lifetime', true) : null;
  }
  // The only event that can end a lifetime grant.
  if (name === 'order_refunded') {
    return decide(!product ? 'all' : lifetime ? 'lifetime' : 'subscription', false);
  }

  // These carry an invoice, not a subscription: its status is paid/refunded. A renewal's
  // new end date arrives in subscription_updated.
  if (name.startsWith('subscription_payment_')) {
    return name === 'subscription_payment_refunded' ? decide('subscription', false) : null;
  }

  if (name.startsWith('subscription_')) {
    const status = attrs.status;
    if (status === 'expired' || status === 'unpaid' || status === 'paused') {
      return decide('subscription', false);
    }
    if (status !== 'active' && status !== 'on_trial' && status !== 'cancelled' && status !== 'past_due') return null;
    // ends_at is set when cancelled; otherwise the next renewal. No date means we do not
    // know how long was paid for, and that must never read as forever.
    const until = ms(attrs.ends_at) || ms(attrs.renews_at);
    return Number.isFinite(until) ? decide('subscription', true, until) : null;
  }

  return null;   // disputes and everything else
}

/**
 * Merge a decision into the record. Lifetime and subscription are tracked apart and
 * `until` is computed from both: null = lifetime, a past time = no Club. A revoke never
 * deletes, so history is kept.
 */
export function applyDecision(existing, decision, nowMs) {
  // Records written before `lifetime` was stored: RTDB drops nulls, so no `until` means lifetime.
  const legacy = existing && existing.lifetime === undefined;
  let lifetime = legacy ? existing.until == null : !!existing?.lifetime;
  let subUntil = (legacy ? existing.until : existing?.subUntil) ?? null;

  if (decision.scope === 'lifetime') lifetime = decision.grant;
  if (decision.scope === 'subscription') subUntil = decision.grant ? decision.until : nowMs - 1;
  if (decision.scope === 'all') { lifetime = false; subUntil = nowMs - 1; }

  return {
    tier: 'club',
    sources: [...new Set([...(existing?.sources || []), decision.source])],
    since: existing?.since ?? nowMs,
    until: lifetime ? null : subUntil ?? nowMs - 1,
    lifetime,
    subUntil,
    ver: 1,
  };
}
