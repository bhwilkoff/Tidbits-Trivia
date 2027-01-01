// What the web's Marathon result says about two runs.
//   node --test tools/test_web_marathon.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { marathonPercent, marathonChange } from '../js/store.js';

// MEASURES (copy): the Marathon result states the change its two percents show, +9% from 65% to 74%
// IF RED (2): fix before merging; the screen would state a wrong figure beside the right ones
// SEEN RED: js/store.js: `return marathonPercent(entry) - marathonPercent(previous);` -> `return Math.round((marathonAccuracy(entry) - marathonAccuracy(previous)) * 100);`
// EXPECTS: docs/SCREENS.md, Marathon result: "Score, accuracy, and the change since last time"
test('the change since the last run is the difference of the percents shown', () => {
  const run = (correct) => ({ correct, total: 200 });
  assert.equal(marathonPercent(run(130)), 65);
  assert.equal(marathonPercent(run(147)), 74);
  assert.equal(marathonChange(run(147), run(130)), 9);
});
