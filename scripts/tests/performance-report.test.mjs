import { test } from 'node:test';
import assert from 'node:assert/strict';
import { compare, summarizePss } from '../performance-report.mjs';

const sample = { device: 'QA', system: 'A', workload: 'feed', cache: 'cold', frames: 100, dropped: 10,
  coldMs: [11,9,10,10,5,12,1,3,30,40] };
test('measures median and normalizes drops by frame count', () => {
  const result = compare(sample, { ...sample, frames: 200, dropped: 14, coldMs: Array(10).fill(8) });
  assert.equal(result.before.coldMedianMs, 10);
  assert.equal(result.coldReductionPercent, 20);
  assert.ok(Math.abs(result.dropReductionPercent - 30) < 1e-8);
  assert.equal(compare({ ...sample, dropped: 0 }, sample).dropReductionPercent, null);
});
test('refuses non-comparable contexts, insufficient launches and bad counters', () => {
  for (const change of [{ cache: 'warm' }, { workload: '' }, { coldMs: [10] }, { dropped: 101 }, { frames: 0 }]) {
    assert.throws(() => compare(sample, { ...sample, ...change }));
  }
});
test('PSS summary reports peak and signed change and rejects restarted traces', () => {
  const csv = 'elapsed_ms,pss_kib\n50,200\n1050,250\n2050,190\n';
  assert.deepEqual(summarizePss(csv), { samples: 3, durationMs: 2000, firstKiB: 200, peakKiB: 250, lastKiB: 190, deltaKiB: -10 });
  assert.throws(() => summarizePss(csv + '0,300'));
  assert.throws(() => summarizePss(csv + '3050,NaN'));
});
