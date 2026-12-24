import { test } from 'node:test';
import assert from 'node:assert/strict';
import { emailToKey, verifySignature, mapEvent, applyDecision } from '../src/entitlements.js';
import { writeEntitlement } from '../src/admin.js';

const FOUNDING = { product_name: 'Tidbits Club — Founding Member', variant_name: 'Default' };
const MONTHLY = { product_name: 'Tidbits Club', variant_name: 'Monthly' };

// The webhook writes a Club entitlement keyed by sha256(email). These pin the
// security-critical + MoR-mapping logic; the admin write (network) is out of scope here.

test('emailToKey is sha256 of the normalized email — matches the identity spine', async () => {
  // shasum -a 256 of "test@example.com"
  assert.equal(await emailToKey('test@example.com'),
    '973dfe463ec85785f5f95af5ba3906eedb2d931c24e69824a89ea65dba4e813b');
  assert.equal(await emailToKey('  Test@Example.COM  '),
    '973dfe463ec85785f5f95af5ba3906eedb2d931c24e69824a89ea65dba4e813b');
});

test('verifySignature accepts a correct HMAC and rejects a tampered one', async () => {
  const secret = 'whsec_test';
  const body = JSON.stringify({ meta: { event_name: 'order_created' } });
  // compute the expected signature the same way the MoR would
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const mac = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(body));
  const sig = [...new Uint8Array(mac)].map((b) => b.toString(16).padStart(2, '0')).join('');

  assert.equal(await verifySignature(body, sig, secret), true);
  assert.equal(await verifySignature(body, sig.toUpperCase(), secret), true);   // case-insensitive
  assert.equal(await verifySignature(body + 'x', sig, secret), false);          // body tampered
  assert.equal(await verifySignature(body, sig, 'wrong_secret'), false);        // wrong secret
});

test('verifySignature fails closed on missing inputs', async () => {
  assert.equal(await verifySignature('', 'sig', 'secret'), false);
  assert.equal(await verifySignature('body', '', 'secret'), false);
  assert.equal(await verifySignature('body', 'sig', ''), false);
});

test('mapEvent grants lifetime on a paid one-time order', () => {
  const d = mapEvent({ meta: { event_name: 'order_created' },
    data: { attributes: { user_email: 'a@b.com', status: 'paid', first_order_item: FOUNDING } } });
  assert.deepEqual(d, { email: 'a@b.com', scope: 'lifetime', grant: true, until: null, source: 'web' });
});

test('mapEvent REVOKES on a refunded one-time order', () => {
  // The hole this closes: a lifetime grant carries `until: null`, so nothing else in
  // the lifecycle can ever expire it. A lapsed subscription times out on its own; a
  // refunded Founding Member would otherwise have kept Club forever, for free.
  const d = mapEvent({ meta: { event_name: 'order_refunded' },
    data: { attributes: { user_email: 'a@b.com', status: 'refunded' } } });
  assert.deepEqual(d, { email: 'a@b.com', scope: 'all', grant: false, until: null, source: 'web' });
});

test('a refund applied over an existing lifetime grant actually ends it', () => {
  const now = 1_800_000_000_000;
  const lifetime = applyDecision(null, { email: 'a@b.com', scope: 'lifetime', grant: true, until: null, source: 'web' }, now);
  assert.equal(lifetime.tier, 'club');
  assert.equal(lifetime.until, null);            // lifetime: no expiry
  const revoked = applyDecision(lifetime, { email: 'a@b.com', scope: 'lifetime', grant: false, until: null, source: 'web' }, now);
  assert.ok(revoked.until !== null && revoked.until <= now,
    'a revoke must set `until` into the past, not leave it null');
});

test('mapEvent grants a subscription until its renewal', () => {
  const renews = '2027-07-21T00:00:00.000Z';
  const d = mapEvent({ meta: { event_name: 'subscription_created' },
    data: { attributes: { user_email: 'a@b.com', status: 'active', renews_at: renews } } });
  assert.equal(d.grant, true);
  assert.equal(d.until, Date.parse(renews));
});

test('mapEvent keeps a cancelled sub until its end date, then revokes on expiry', () => {
  const ends = '2027-01-01T00:00:00.000Z';
  const cancelled = mapEvent({ meta: { event_name: 'subscription_updated' },
    data: { attributes: { user_email: 'a@b.com', status: 'cancelled', ends_at: ends } } });
  assert.equal(cancelled.grant, true);            // still valid until period end
  assert.equal(cancelled.until, Date.parse(ends));

  const expired = mapEvent({ meta: { event_name: 'subscription_expired' },
    data: { attributes: { user_email: 'a@b.com', status: 'expired' } } });
  assert.equal(expired.grant, false);
});

test('mapEvent ignores irrelevant or malformed events', () => {
  // `order_refunded` used to be asserted here as "ignored". That assertion was
  // pinning the bug rather than the contract — see the revoke test above. A dispute
  // is still ignored: it is a bank-side hold, not a decided outcome.
  assert.equal(mapEvent({ meta: { event_name: 'dispute_created' }, data: { attributes: { user_email: 'a@b.com' } } }), null);
  assert.equal(mapEvent({ meta: { event_name: 'order_created' }, data: { attributes: {} } }), null);   // no email
  assert.equal(mapEvent({}), null);
  assert.equal(mapEvent(null), null);
});

test('applyDecision grants club, is additive on sources, and preserves since', () => {
  const now = 1_800_000_000_000;
  const granted = applyDecision(null, { scope: 'lifetime', grant: true, until: null, source: 'web' }, now);
  assert.equal(granted.tier, 'club');
  assert.deepEqual(granted.sources, ['web']);
  assert.equal(granted.since, now);
  assert.equal(granted.until, null);

  // a later apple mirror keeps the original since and adds the source
  const both = applyDecision(granted, { scope: 'lifetime', grant: true, until: null, source: 'apple' }, now + 1000);
  assert.deepEqual(both.sources.sort(), ['apple', 'web']);
  assert.equal(both.since, now);
});

test('applyDecision revokes by expiring in the past, never by deleting', () => {
  const now = 1_800_000_000_000;
  const revoked = applyDecision({ tier: 'club', sources: ['web'], since: 1 }, { scope: 'subscription', grant: false, source: 'web' }, now);
  assert.equal(revoked.tier, 'club');           // record preserved
  assert.ok(revoked.until < now);               // but expired
});

const NOW = Date.parse('2027-01-10T00:00:00Z');
const RENEWS = '2027-02-10T00:00:00Z';
const event = (name, attributes) => ({ meta: { event_name: name }, data: { attributes: { user_email: 'a@b.com', ...attributes } } });
const invoice = (name, status) => event(name, { status, subscription_id: 1 });
const sub = (name, status, extra = { renews_at: RENEWS }) => event(name, { status, ...extra });
const run = (start, ...events) => events.reduce((rec, e) => {
  const d = mapEvent(e);
  return d ? applyDecision(rec, d, NOW) : rec;
}, start);
const hasClub = (r) => !!r && (r.until == null || r.until > NOW);
const founding = (name, status) => event(name, { status, first_order_item: FOUNDING });
const monthlyOrder = (name, status) => event(name, { status, first_order_item: MONTHLY });

// Every event the webhook subscribes to, applied to an active subscriber.
for (const [e, keeps] of [
  [monthlyOrder('order_created', 'paid'), true],
  [monthlyOrder('order_refunded', 'refunded'), false],
  [sub('subscription_created', 'active'), true],
  [sub('subscription_updated', 'past_due'), true],
  [sub('subscription_cancelled', 'cancelled', { ends_at: RENEWS }), true],
  [sub('subscription_resumed', 'active'), true],
  [sub('subscription_expired', 'expired', {}), false],
  [sub('subscription_paused', 'paused'), false],
  [sub('subscription_unpaused', 'active'), true],
  [sub('subscription_plan_changed', 'active'), true],
  [invoice('subscription_payment_success', 'paid'), true],
  [invoice('subscription_payment_failed', 'pending'), true],
  [invoice('subscription_payment_recovered', 'paid'), true],
  [invoice('subscription_payment_refunded', 'refunded'), false],
]) {
  test(`${e.meta.event_name}: subscriber ${keeps ? 'keeps' : 'loses'} Club, Founding Member keeps it`, () => {
    const subscriber = run(null, sub('subscription_created', 'active'));
    assert.equal(hasClub(run(subscriber, e)), keeps);
    const member = run(null, founding('order_created', 'paid'), sub('subscription_created', 'active'));
    assert.equal(hasClub(run(member, e)), true);
  });
}

test('a subscription order is never a lifetime grant', () => {
  assert.equal(run(null, monthlyOrder('order_created', 'paid')), null);
});

test('an active subscription with no end date grants nothing', () => {
  assert.equal(run(null, sub('subscription_created', 'active', {})), null);
});

test('only an order refund ends a lifetime grant, including one stored by the old code', () => {
  const old = { tier: 'club', sources: ['web'], ver: 1 };   // RTDB dropped until: null
  assert.equal(hasClub(run(old, sub('subscription_expired', 'expired', {}))), true);
  assert.equal(hasClub(run(old, founding('order_refunded', 'refunded'))), false);
});

test('a failed entitlement read writes nothing', async () => {
  const pair = await crypto.subtle.generateKey(
    { name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' },
    true, ['sign']);
  const der = await crypto.subtle.exportKey('pkcs8', pair.privateKey);
  const env = { FIREBASE_SA_EMAIL: 'sa@x', FIREBASE_DB_URL: 'https://db.invalid',
    FIREBASE_SA_PRIVATE_KEY: `-----BEGIN PRIVATE KEY-----\n${Buffer.from(der).toString('base64')}\n-----END PRIVATE KEY-----` };
  const real = globalThis.fetch;
  let wrote = false;
  globalThis.fetch = async (url, init) => {
    if (String(url).includes('oauth2')) return new Response(JSON.stringify({ access_token: 't' }));
    if (init?.method === 'PUT') wrote = true;
    return new Response('boom', { status: 500 });
  };
  try {
    await assert.rejects(writeEntitlement(env, 'k', { scope: 'subscription', grant: false, source: 'web' }), /rtdb read 500/);
  } finally { globalThis.fetch = real; }
  assert.equal(wrote, false);
});
