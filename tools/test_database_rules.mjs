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

test('a stranger cannot take over an online match room, and an abandoned one can be reused', async () => {
  const meta = (tok, body) => call('PUT', 'rooms/ABCD/meta', tok, body);
  const ann = token('ann'), bob = token('bob');
  assert.equal(await meta(bob, { host: 'ann', createdAt: Date.now(), state: 'lobby' }), false);
  assert.equal(await meta(ann, { host: 'ann', createdAt: Date.now() * 2, state: 'lobby' }), false);
  assert.equal(await meta(ann, { host: 'ann', createdAt: 'never', state: 'lobby' }), false);
  assert.equal(await meta(ann, { host: 'ann', createdAt: Date.now(), state: 'lobby' }), true);
  assert.equal(await call('PATCH', 'rooms/ABCD/meta', ann, { state: 'playing', questions: '[]' }), true);
  assert.equal(await call('PUT', 'rooms/ABCD/players/bob', bob, { name: 'Bob', score: 0 }), true);
  assert.equal(await meta(bob, { host: 'bob', createdAt: Date.now(), state: 'lobby' }), false);
  assert.equal(await call('PATCH', 'rooms/ABCD/meta', bob, { state: 'finished' }), false);
  await call('PUT', 'rooms/ABCD/meta/createdAt', 'owner', Date.now() - 2 * 86400000);
  assert.equal(await meta(bob, { host: 'bob', createdAt: Date.now(), state: 'lobby' }), true);
});

const quiz = (id, by, patch) => ({
  v: 1, id, t: 'Jazz Legends', tp: 'Jazz', by, bn: 'Ann', at: 1, m: 'mix',
  qs: ['src:desc:Q1339', { i: 'src:describe:Ornette_Coleman', s: 'picture' },
    ['live:1', 'Prompt?', ['a', 'b', 'c', 'd'], 2, 'music', 3, 'Because.', 'Jazz', 'https://en.wikipedia.org/wiki/Jazz']],
  ...patch,
});

test('a quiz is shared under your own name, once, and at a sane size', async () => {
  const ann = token('ann'), bob = token('bob');
  const put = (tok, id, body) => call('PUT', `quizzes/${id}`, tok, body);
  assert.equal(await put(ann, 'k7m3qp9x2r', quiz('k7m3qp9x2r', 'ann')), true);
  assert.equal(await put(bob, 'k7m3qp9x2r', quiz('k7m3qp9x2r', 'bob')), false);
  assert.equal(await put(bob, 'k7m3qp9x2s', quiz('k7m3qp9x2s', 'ann')), false);
  assert.equal(await put(ann, 'k7m3qp9x2t', quiz('other', 'ann')), false);
  const refused = [
    { t: 'x'.repeat(501) }, { extra: 1 }, { qs: 'x'.repeat(9999) }, { qs: [['1', 'p', [], 0, 'c', 1, '', '', '', 'tenth']] }, { qs: ['x'.repeat(301)] },
    { qs: Array(201).fill('src:desc:Q1') }, { qs: [['id', 'x'.repeat(4001)]] },
    { qs: [['id', 'p', ['x'.repeat(1001)]]] }, { qs: [['id', 'p', [['deep']]]] },
  ];
  for (const patch of refused) {
    assert.equal(await put(ann, 'k7m3qp9x2u', quiz('k7m3qp9x2u', 'ann', patch)), false, JSON.stringify(patch).slice(0, 40));
  }
  assert.equal(await call('DELETE', 'quizzes/k7m3qp9x2r', bob), false);
  assert.equal(await call('DELETE', 'quizzes/k7m3qp9x2r', ann), true);
});

test('a phone remote command is small and complete', async () => {
  const send = (body) => call('PUT', 'live/ABCD/control', token('ann'), body);
  assert.equal(await send({ id: 1, verb: 'next', pin: '123456' }), true);
  assert.equal(await send({ id: 1, verb: 'next', pin: '123456', from: 'ann' }), true);
  assert.equal(await send({ id: 1, verb: 'next', pin: '123456', from: 'bob' }), false);
  assert.equal(await send({ id: 1, verb: 'next' }), false);
  assert.equal(await send({ id: 1, verb: 'next', pin: '123456', extra: 'x' }), false);
  assert.equal(await send({ id: 1, verb: 'x'.repeat(17), pin: '123456' }), false);
});

test("the Worker's timer can find every key one email holds", async () => {
  await call('PUT', `emailOwners/${key('dee@example.com')}`, 'owner', 'dee@example.com');
  await call('PUT', `emailOwners/${'0'.repeat(64)}`, 'owner', 'dee@example.com');
  const find = async (query) => {
    const res = await fetch(`http://${HOST}/emailOwners.json?ns=${NS}&${new URLSearchParams(query)}`, { headers: { authorization: 'Bearer owner' } });
    assert.ok(res.ok, `${res.status} ${await res.clone().text()}`);
    return Object.keys(await res.json()).length;
  };
  assert.equal(await find({ orderBy: '"$value"', equalTo: '"dee@example.com"' }), 2);
  assert.equal(await find({ orderBy: '"$key"', startAt: `"${'0'.repeat(64)}"`, limitToFirst: 1 }), 1);
});

test('the host of a reused match code can clear the earlier players, and nobody else can', async () => {
  const ann = token('ann'), bob = token('bob'), cat = token('cat');
  await call('PUT', 'rooms/WXYZ', 'owner', { meta: { host: 'ann', createdAt: Date.now() - 2 * 86400000 }, players: { bob: { name: 'Bob' } } });
  assert.equal(await call('DELETE', 'rooms/WXYZ/players', cat), false);
  assert.equal(await call('PUT', 'rooms/WXYZ/meta', cat, { host: 'cat', createdAt: Date.now(), state: 'lobby' }), true);
  assert.equal(await call('PUT', 'rooms/WXYZ/players/bob', cat, { name: 'Planted' }), false);
  assert.equal(await call('DELETE', 'rooms/WXYZ/players', ann), false);
  assert.equal(await call('DELETE', 'rooms/WXYZ/players', cat), true);
});

test('only the host answers a phone remote, and any phone can hear it', async () => {
  const host = token('host'), phone = token('phone');
  await call('PUT', 'live/RACK/meta', 'owner', { host: 'host', createdAt: 1 });
  const ack = { id: 1, to: 'phone', reason: 'pin' };
  assert.equal(await call('PUT', 'live/RACK/remoteAck', phone, ack), false);
  assert.equal(await call('PUT', 'live/RACK/remoteAck', host, ack), true);
  assert.equal(await call('GET', 'live/RACK/remoteAck', phone), true);
});
