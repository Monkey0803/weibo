import { test } from 'node:test';
import assert from 'node:assert/strict';
import { checkEndurance } from '../check-endurance.mjs';

const rows = Array.from({length: 61}, (_,i) => i);
const pss = ['elapsed_ms,pss_kib', ...rows.map(i => i*30000 + ',' + (i+150))].join('\n');
const progress = ['elapsed_ms,pid,tick,first_visible,ark_heap_kib',
  ...rows.map(i => [i*30000, 42, i*15+1, i+1, 100].join(','))].join('\n');

test('requires paired half-hour samples and tracks five-minute medians', () => {
  const report = checkEndurance(pss, progress);
  assert.equal(report.changes, 60);
  assert.equal(report.fiveMinuteMediansKiB[0].pss, 154.5);
  assert.equal(report.maxGapMs, 30000);
});
test('rejects short, mismatched, restarted, or motionless runs', () => {
  const shorten = s => s.slice(0, s.lastIndexOf('\n'));
  assert.throws(() => checkEndurance(shorten(pss), shorten(progress)));
  for (const invalid of [shorten(progress),progress.replace('30000,42,','30000,43,'),
    progress.replace('30000,42,16','30000,42,1'),progress.replace(/,\d+,100$/gm,',1,100')]) {
    assert.throws(() => checkEndurance(pss, invalid));
  }
});

test('rejects an advancing timer when the list stops moving midway', () => {
  const stalled = progress.split('\n').map((line, index) =>
    index > 30 ? line.replace(/,\d+,100$/, ',30,100') : line).join('\n');
  assert.throws(() => checkEndurance(pss, stalled), /Insufficient activity/);
});
