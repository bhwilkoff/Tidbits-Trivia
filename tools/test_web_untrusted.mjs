// What another person's data may put on the page: a shared quiz row, a room's frame.
// A failure here means a link or a count from a stranger reached the page as written.
//   node --test tools/test_web_untrusted.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { quizFromWire, resolveQuiz, webLink, count, cleanPlayers, cleanClosest } from '../js/quiz.js';
import { cleanPub, newRecap, observe } from '../js/liverecap.js';

const row = (link) => ['live:1', 'Q?', ['a', 'b', 'c', 'd'], 0, 'history', 3, 'because', 'Lydia', link];
const played = (link) => {
  const quiz = quizFromWire({ v: 1, id: 'abc', t: 'T', by: 'u', at: 1, qs: [row(link), row(link), row(link)] });
  return resolveQuiz(quiz, () => null).questions[0].sourceURL;
};

test('a shared quiz keeps its Wikipedia link', () => {
  assert.equal(played('https://en.wikipedia.org/wiki/Lydia'), 'https://en.wikipedia.org/wiki/Lydia');
});

test('a shared quiz cannot carry a link that is not a web page', () => {
  for (const link of ['javascript:alert(1)', ' JavaScript:alert(1)', 'data:text/html,<script>1</script>',
    'file:///C:/Windows/System32/calc.exe', 'tel:911', 'http://example.com', '/relative', { toString() { return 'https://x'; } }]) {
    assert.equal(played(link), '', String(link));
  }
});

test('a room frame keeps what an honest host sends', () => {
  const pub = { qid: 'r0q0', phase: 'question', round: 1, qNum: 2, qTotal: 5, points: 3, deadline: 1757000000000,
    numeric: { min: 0, max: 100, step: 5, unit: 'km' }, jokerRounds: [{ index: 1, title: 'History' }],
    board: { tiers: [1, 2], categories: ['A'], remaining: 4, points: 900 },
    source: { title: 'Lydia', url: 'https://en.wikipedia.org/wiki/Lydia' } };
  assert.deepEqual(cleanPub(pub), pub);
});

test('a room frame cannot put markup where a count or a link goes', () => {
  const x = '"><img src=x onerror=alert(1)>';
  const p = cleanPub({ qid: 'r0q0', phase: 'reveal', round: x, qNum: x, qTotal: x, points: [x], deadline: x,
    numeric: { min: x, max: 9 }, jokerRounds: [{ index: x, title: 'T' }, { index: 2, title: 'ok' }],
    board: { tiers: [1, x], remaining: x, points: x }, source: { title: 'Lydia', url: 'javascript:alert(1)' } });
  assert.equal(JSON.stringify(p).includes('onerror'), false);
  assert.equal(JSON.stringify(p).includes('javascript:'), false);
  assert.deepEqual(p.jokerRounds, [{ index: 2, title: 'ok' }]);
  assert.equal(p.source.title, 'Lydia');
  assert.equal(observe(newRecap(), p, 0).entries[0].sourceURL, null);
});

test('webLink', () => {
  assert.equal(webLink('https://en.wikipedia.org/wiki/A_(b)'), 'https://en.wikipedia.org/wiki/A_(b)');
  assert.equal(webLink(null), '');
});

test('an opponent cannot write markup where their score is printed', () => {
  const x = '<img src=x onerror=alert(1)>';
  assert.deepEqual(cleanPlayers({ a: { name: 'Ann', done: true, score: 320 }, b: { name: 'Bo', score: x }, c: { name: 'Cy' }, d: x }),
    { a: { name: 'Ann', done: true, score: 320 }, b: { name: 'Bo', score: 0 }, c: { name: 'Cy', score: 0 } });
  assert.deepEqual(cleanPlayers(null), {});
  assert.equal(count(x), 0);
  assert.equal(count([x]), 0);
  assert.equal(count(7), 7);
});

test('a Closest Call from another player is a range of numbers or nothing', () => {
  const good = { min: 0, max: 100, step: 5, answer: 40, tolerance: 20, unit: 'km' };
  assert.deepEqual(cleanClosest(good), good);
  assert.equal(cleanClosest({ ...good, max: '"><script>' }), null);
  assert.equal(cleanClosest(undefined), null);
});

test('the Club testing switch works on a local server and nowhere else', async () => {
  globalThis.localStorage ??= { getItem: () => null, setItem() {}, removeItem() {} };
  const { forceClub } = await import('../js/entitlement.js');
  const on = { getItem: () => '1' }, off = { getItem: () => null };
  assert.equal(forceClub({ hostname: 'localhost', search: '?club=1' }, off), true);
  assert.equal(forceClub({ hostname: '127.0.0.1', search: '' }, on), true);
  assert.equal(forceClub({ hostname: 'localhost', search: '' }, off), false);
  for (const hostname of ['tidbitstrivia.com', 'www.tidbitstrivia.com', 'localhost.example.com']) {
    assert.equal(forceClub({ hostname, search: '?club=1' }, on), false, hostname);
  }
});
