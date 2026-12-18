import { readFileSync } from 'node:fs';

export function summarizePss(csv) {
  const [header, ...rows] = csv.trim().split(/\r?\n/);
  if (header !== 'elapsed_ms,pss_kib' || rows.length < 2) throw new Error('Expected a PSS trace with at least two samples');
  let start, end, first, last, peak = 0;
  for (const row of rows) {
    const [time, value] = row.split(',').map(Number);
    if (!/^\d+,\d+$/.test(row) || !Number.isSafeInteger(time) || !Number.isSafeInteger(value) ||
        value <= 0 || time <= end) throw new Error('Invalid PSS trace or non-increasing timestamp');
    start ??= time;
    first ??= value;
    end = time;
    last = value;
    peak = Math.max(peak, value);
  }
  return { samples: rows.length, durationMs: end - start, firstKiB: first, peakKiB: peak, lastKiB: last, deltaKiB: last - first };
}

function metrics(data) {
  const { coldMs, frames, dropped } = data;
  if (!Array.isArray(coldMs) || coldMs.length < 10 || coldMs.some(n => !Number.isFinite(n) || n <= 0) ||
      !Number.isSafeInteger(frames) || frames <= 0 || !Number.isSafeInteger(dropped) || dropped < 0 || dropped > frames) {
    throw new Error('Expected at least ten positive cold startup times and valid frame counts');
  }
  const values = [...coldMs].sort((a,b) => a - b);
  const mid = Math.floor(values.length / 2);
  return { coldMedianMs: (values[mid] + values[Math.floor((values.length - 1) / 2)]) / 2, dropRate: dropped / frames };
}

export function compare(before, after) {
  for (const key of ['device', 'system', 'workload', 'cache']) {
    if (typeof before[key] !== 'string' || !before[key].trim() || before[key] !== after[key]) {
      throw new Error('Missing or mismatched comparison context: ' + key);
    }
  }
  const old = metrics(before);
  const current = metrics(after);
  const reduction = (a,b) => a === 0 ? null : (a - b) / a * 100;
  return { before: old, after: current,
    coldReductionPercent: reduction(old.coldMedianMs, current.coldMedianMs),
    dropReductionPercent: reduction(old.dropRate, current.dropRate) };
}

if (import.meta.main) {
  const files = process.argv.slice(2);
  if (files.length !== 1 && files.length !== 2) throw new Error('Expected trace.csv or before.json after.json');
  const [a,b] = files.map(file => readFileSync(file, 'utf8'));
  const result = files.length === 1 ? summarizePss(a) : compare(JSON.parse(a), JSON.parse(b));
  console.log(JSON.stringify(result, null, 2));
}
