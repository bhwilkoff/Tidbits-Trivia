// database.rules.json against the RTDB emulator: when a live room takes an answer. A
// failure here means a table can pick its own arrival time or answer after the reveal.
//   npx firebase-tools@14 emulators:exec --only database --project demo-tidbits 'node --test tools/test_live_answer_rules.mjs'
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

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

// A live night is host-scored from what the tables wrote, in the order the server saw it.
const STAMP = { '.sv': 'timestamp' };
async function night(code, pub) {
  await call('PUT', `live/${code}`, 'owner', {
    meta: { host: 'host', createdAt: 1 },
    pub: { qid: 'r0q0', phase: 'question', prompt: 'Q?', ...pub },
  });
  return (uid, qid, body) => call('PUT', `live/${code}/answers/${qid}/${uid}`, token(uid), body);
}

test('a table answers the question in play, stamped by the server', async () => {
  const answer = await night('AAAA');
  assert.equal(await answer('t1', 'r0q0', { choice: 1, ts: 5, sv: STAMP }), true);
  assert.equal(await answer('t1', 'r0q0', { ts: 5, sv: STAMP }), true);            // a buzz
});

test('a table cannot choose when its answer arrived', async () => {
  const answer = await night('AAAB');
  assert.equal(await answer('t1', 'r0q0', { choice: 1, ts: 1, sv: 1 }), false);
  assert.equal(await answer('t1', 'r0q0', { choice: 1, ts: 1 }), false);
});

test('the host, who plays on the hosting device, may still answer without a stamp', async () => {
  const answer = await night('AAAC');
  assert.equal(await answer('host', 'r0q0', { choice: 1, ts: 5 }), true);
});

test('pencils down, the reveal, and any other question refuse an answer', async () => {
  const body = { choice: 1, ts: 5, sv: STAMP };
  assert.equal(await (await night('AAAD', { locked: true }))('t1', 'r0q0', body), false);
  assert.equal(await (await night('AAAE', { phase: 'reveal', answerIndex: 1 }))('t1', 'r0q0', body), false);
  assert.equal(await (await night('AAAF', { phase: 'ended' }))('t1', 'r0q0', body), false);
  const answer = await night('AAAG');
  assert.equal(await answer('t1', 'r0q1', body), false);
  assert.equal(await answer('t1', 'r0q0', body), true);
});

test('part of an answer cannot be rewritten to keep an early arrival time', async () => {
  const answer = await night('AAAH');
  assert.equal(await answer('t1', 'r0q0', { choice: 1, ts: 5, sv: STAMP }), true);
  await new Promise((r) => setTimeout(r, 5));
  assert.equal(await call('PUT', 'live/AAAH/answers/r0q0/t1/choice', token('t1'), 2), false);
  assert.equal(await call('PATCH', 'live/AAAH/answers/r0q0/t1', token('t1'), { choice: 2 }), false);
  assert.equal(await call('PATCH', 'live/AAAH/answers/r0q0/t1', token('t1'), { choice: 2, sv: STAMP }), true);
});
