import { readFileSync } from 'node:fs';
import { summarizePss } from './performance-report.mjs';

function median(values) {
  const sorted = [...values].sort((a,b) => a-b);
  return (sorted[Math.floor((sorted.length-1)/2)] + sorted[Math.floor(sorted.length/2)]) / 2;
}

export function checkEndurance(pss, progress) {
  const summary = summarizePss(pss);
  const samples = pss.trim().split(/\r?\n/).slice(1).map(line => line.split(',').map(Number));
  const [header, ...rows] = progress.trim().split(/\r?\n/);
  if (header !== 'elapsed_ms,pid,tick,first_visible,ark_heap_kib' || rows.length !== samples.length) {
    throw new Error('Unpaired memory and activity traces');
  }
  if (summary.durationMs < 1800000) throw new Error('Less than 30 minutes of observations');
  const windows = Array.from({ length: 6 }, () => ({ pss: [], heap: [] }));
  let pid, lastTick = 0, lastVisible, maxGapMs = 0, changes = 0;
  let lastMotion = samples[0][0], maxStationaryMs = 0;
  for (const [index, line] of rows.entries()) {
    const [ms, processId, tick, visible, heap] = line.split(',').map(Number);
    pid ??= processId;
    if (!/^\d+(,\d+){4}$/.test(line) || ms !== samples[index][0] || !processId || processId !== pid ||
      tick <= lastTick || visible < 1 || visible > 120 || heap <= 0) throw new Error('Invalid activity sample at ' + index);
    if (index) {
      maxGapMs = Math.max(maxGapMs, ms - samples[index-1][0]);
      if (visible !== lastVisible) {
        changes++;
        lastMotion = ms;
      }
      maxStationaryMs = Math.max(maxStationaryMs, ms - lastMotion);
    }
    lastVisible = visible;
    lastTick = tick;
    const bucket = windows[Math.floor((ms - samples[0][0]) / 300000)];
    if (bucket) {
      bucket.pss.push(samples[index][1]);
      bucket.heap.push(heap);
    }
  }
  if (maxGapMs > 60000 || maxStationaryMs > 60000 || changes === 0) throw new Error('Insufficient activity evidence');
  return { ...summary, pid, lastTick, changes, maxGapMs, maxStationaryMs,
    fiveMinuteMediansKiB: windows.map(w => ({ pss: median(w.pss), arkHeap: median(w.heap) })) };
}

if (import.meta.main) {
  const [pss, progress] = process.argv.slice(2).map(path => readFileSync(path,'utf8'));
  console.log(JSON.stringify(checkEndurance(pss, progress), null, 2));
}
