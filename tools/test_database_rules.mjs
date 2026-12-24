// database.rules.json against the RTDB emulator: who may take a profile, plant a board
// row, or touch another player's duel inbox. Run in CI:
//   npx firebase-tools emulators:exec --only database --project demo-tidbits 'node tools/test_database_rules.mjs'
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';

const HOST = process.env.FIREBASE_DATABASE_EMULATOR_HOST;
const NS = 'demo-tidbits-default-rtdb';
assert.ok(HOST, 'run under firebase emulators:exec');

// The emulator accepts unsigned ID tokens, so each test can be anyone.
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
function token(uid, email) {
  const now = Math.floor(Date.now() / 1000);
  return `${b64({ alg: 'none', typ: 'JWT' })}.${b64({
    iss: 'https://securetoken.google.com/demo-tidbits', aud: 'demo-tidbits',
    sub: uid, user_id: uid, iat: now, exp: now + 3600,
    ...(email ? { email, email_verified: true } : {}),
    firebase: { sign_in_provider: email ? 'google.com' : 'anonymous', identities: {} },
  })}.`;
}
const key = (email) => createHash('sha256').update(email).digest('hex');

async function call(method, path, tok, body) {
  const admin = tok === 'owner';
  const res = await fetch(`http://${HOST}/${path}.json?ns=${NS}${admin || !tok ? '' : `&auth=${tok}`}`, {
    method, headers: admin ? { authorization: 'Bearer owner' } : {},
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  if (res.status === 401 || res.status === 403) return false;
  const text = await res.text();
  assert.ok(res.ok, `${method} ${path}: ${res.status} ${text}`);
  return true;
}

const loaded = await fetch(`http://${HOST}/.settings/rules.json?ns=${NS}`, {
  method: 'PUT', headers: { authorization: 'Bearer owner' },
  body: readFileSync(new URL('../database.rules.json', import.meta.url)),
});
assert.ok(loaded.ok, `rules did not load: ${await loaded.text()}`);

const VICTIM = 'victimUid0000000000000000000';
const profile = { name: 'V', createdAt: 1 };
const mallory = token('mallory', 'mallory@example.com');

test("a signed-in stranger cannot claim an anonymous player's uid", async () => {
  await call('PUT', `players/${VICTIM}`, 'owner', profile);
  assert.equal(await call('PUT', `emailOwners/${VICTIM}`, mallory, 'mallory@example.com'), false);
  assert.equal(await call('PUT', `players/${VICTIM}`, mallory, { name: 'M', createdAt: 2 }), false);
});

test('a claim made before the fix no longer opens the profile', async () => {
  await call('PUT', `emailOwners/${VICTIM}`, 'owner', 'mallory@example.com');
  assert.equal(await call('PUT', `players/${VICTIM}`, mallory, { name: 'M', createdAt: 2 }), false);
  assert.equal(await call('GET', `dailyLog/${VICTIM}`, mallory), false);
  assert.equal(await call('PUT', `dailyLog/${VICTIM}`, mallory, { x: 1 }), false);
});

test('a signed-in player still claims and writes their own email key', async () => {
  const email = 'ann@example.com';
  const ann = token('ann', email);
  assert.equal(await call('PUT', `emailOwners/${key(email)}`, ann, email), true);
  assert.equal(await call('PUT', `players/${key(email)}`, ann, profile), true);
  assert.equal(await call('PUT', `dailyLog/${key(email)}`, ann, { '2027-01-01': 1 }), true);
  assert.equal(await call('PUT', `players/ann`, ann, profile), true);
});

const row = { name: 'Ann', avatarSeed: '', score: 1820, correct: 7, marks: '1111111', ms: 1, at: 1 };
const board = (day, patch) => call('PUT', `dailyBoard/${day}/u1`, token('u1'), { ...row, ...patch });

test('the Daily board takes a real row and refuses a malformed one', async () => {
  assert.equal(await board('2027-01-01', {}), true);
  assert.equal(await board('2027-01-01', { score: 'x' }), false);
  assert.equal(await board('2027-01-01', { score: 999999 }), false);
  assert.equal(await board('2027-01-01', { name: 7 }), false);
  assert.equal(await board('2027-01-01', { name: 'n'.repeat(65) }), false);
  assert.equal(await board('zzzz', {}), false);
});

test('standings need a numeric score and a short name', async () => {
  const put = (body) => call('PUT', 'standings/2027-q1/pub/u1', token('u1'), body);
  assert.equal(await put({ name: 'Ann', score: 10, nights: 1, updatedAt: 1 }), true);
  assert.equal(await put({ name: 'Ann', score: 'x' }), false);
  assert.equal(await put({ name: 5, score: 1 }), false);
});

test("a duel invite can be sent as yourself, and only its recipient removes it", async () => {
  const path = 'duelInbox/bob/d1';
  const send = (tok, from) => call('PUT', path, tok, { from, fromName: 'A', at: 1 });
  assert.equal(await send(token('mallory'), 'ann'), false);
  assert.equal(await send(token('ann'), 'ann'), true);
  assert.equal(await send(token('mallory'), 'mallory'), false);
  assert.equal(await call('DELETE', path, token('mallory')), false);
  assert.equal(await call('DELETE', path, token('bob')), true);
});
