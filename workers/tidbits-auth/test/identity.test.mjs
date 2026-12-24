import { test, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import { emailToKey } from '../src/entitlements.js';
import { sweepEmailOwners } from '../src/admin.js';
import worker from '../src/index.js';

const PROJECT = 'demo';
const ALG = { name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' };
const google = await crypto.subtle.generateKey(ALG, true, ['sign', 'verify']);
const forger = await crypto.subtle.generateKey(ALG, true, ['sign', 'verify']);
const pem = `-----BEGIN PRIVATE KEY-----\n${Buffer.from(await crypto.subtle.exportKey('pkcs8', google.privateKey)).toString('base64')}\n-----END PRIVATE KEY-----`;
const env = { FIREBASE_SA_EMAIL: 'sa', FIREBASE_SA_PRIVATE_KEY: pem, FIREBASE_DB_URL: 'https://db.test', FIREBASE_PROJECT_ID: PROJECT };

const b64 = (x) => Buffer.from(x).toString('base64url');
async function idToken(claims = {}, { signer = google, alg = 'RS256' } = {}) {
  const now = Math.floor(Date.now() / 1000);
  const body = `${b64(JSON.stringify({ alg, kid: 'k1' }))}.${b64(JSON.stringify({
    aud: PROJECT, iss: `https://securetoken.google.com/${PROJECT}`, sub: 'ann', iat: now, exp: now + 600,
    email: 'Ann@example.com', email_verified: true, ...claims }))}`;
  return `${body}.${b64(await crypto.subtle.sign(ALG.name, signer.privateKey, Buffer.from(body)))}`;
}

// A stand-in database holding only emailOwners.
const realFetch = globalThis.fetch;
afterEach(() => { globalThis.fetch = realFetch; });
async function backend(owners) {
  const jwk = { ...(await crypto.subtle.exportKey('jwk', google.publicKey)), kid: 'k1' };
  globalThis.fetch = async (url, init = {}) => {
    const u = new URL(url);
    if (u.pathname.includes('/jwk/')) return Response.json({ keys: [jwk] });
    if (u.host === 'oauth2.googleapis.com') return Response.json({ access_token: 't' });
    const key = u.pathname.match(/^\/emailOwners\/(.+)\.json$/)?.[1];
    if (key) { owners[key] = JSON.parse(init.body); return Response.json(owners[key]); }
    if (init.method === 'PATCH') {
      for (const [k, v] of Object.entries(JSON.parse(init.body))) if (v === null) delete owners[k]; else owners[k] = v;
      return Response.json({});
    }
    const from = JSON.parse(u.searchParams.get('startAt') || '""');
    return Response.json(Object.fromEntries(Object.entries(owners).sort(([x], [y]) => (x < y ? -1 : 1))
      .filter(([k]) => k >= from).slice(0, Number(u.searchParams.get('limitToFirst')))));
  };
  return owners;
}
const claim = (body) => worker.fetch(new Request('https://w.test/identity/claim', { method: 'POST', body }), env);

test('the verified owner gets their key back from someone else', async () => {
  const key = await emailToKey('ann@example.com');
  const owners = await backend({ [key]: 'mallory@example.com' });
  assert.equal((await claim(await idToken())).status, 200);
  assert.deepEqual(owners, { [key]: 'Ann@example.com' });
});

test('a token that proves nothing writes nothing', async () => {
  const owners = await backend({});
  const now = Math.floor(Date.now() / 1000);
  const good = (await idToken()).split('.');
  const bad = {
    forged: [await idToken({}, { signer: forger }), 401],
    unsigned: [await idToken({}, { alg: 'none' }), 401],
    'other project': [await idToken({ aud: 'other' }), 401],
    'other issuer': [await idToken({ iss: 'https://accounts.google.com' }), 401],
    expired: [await idToken({ exp: now - 1 }), 401],
    'email swapped after signing': [[good[0], (await idToken({ email: 'bob@example.com' })).split('.')[1], good[2]].join('.'), 401],
    unverified: [await idToken({ email_verified: false }), 403],
    anonymous: [await idToken({ email: undefined, email_verified: undefined }), 403],
    garbage: ['a.b.c', 401],
    empty: ['', 401],
  };
  for (const [name, [token, status]] of Object.entries(bad)) assert.equal((await claim(token)).status, status, name);
  assert.deepEqual(owners, {});
});

test('the timer removes only keys that are not their email', async () => {
  const ann = await emailToKey('ann@example.com');
  const bob = await emailToKey('bob@example.com');
  const owners = await backend({ [ann]: 'Ann@example.com', [bob]: 'mallory@example.com', short: 'x@example.com' });
  await worker.scheduled({}, env);
  assert.deepEqual(owners, { [ann]: 'Ann@example.com' });
});

test('junk entries cannot hide a false one from the timer', async () => {
  const key = await emailToKey('ann@example.com');
  const junk = Array.from({ length: 1000 }, (_, i) => [`0000${String(i).padStart(4, '0')}`, 'mallory@example.com']);
  const owners = await backend({ ...Object.fromEntries(junk), [key]: 'mallory@example.com' });
  await sweepEmailOwners(env, key.slice(0, 2));
  assert.equal(owners[key], undefined);
});
