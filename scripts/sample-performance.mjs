#!/usr/bin/env node
// Read-only sampling. A QA operator drives the workload on a dedicated target.
import { execFileSync } from 'node:child_process';
import { setTimeout as delay } from 'node:timers/promises';
import { performance } from 'node:perf_hooks';

const [device, duration = '1800', interval = '30'] = process.argv.slice(2);
const endurance = process.argv.includes('--endurance');
const seconds = Number(duration);
const step = Number(interval);
if (!device || !Number.isInteger(seconds) || seconds < 0 || !Number.isInteger(step) || step < 1) {
  throw new Error('Usage: node scripts/sample-performance.mjs DEVICE [seconds] [interval]');
}
const shell = (...args) => execFileSync('hdc', ['-t', device, 'shell', ...args],
  { encoding: 'utf8', timeout: 60000, maxBuffer: 8 * 1024 * 1024 }).trim();
const pid = () => shell('pidof', 'com.example.weibo');
const processId = pid();
if (!/^\d+$/.test(processId)) throw new Error('Open Weilan on the selected device first.');
const start = performance.now();
console.log('elapsed_ms,pss_kib');
if (endurance) console.error('elapsed_ms,pid,tick,first_visible,ark_heap_kib');
let previousTick = 0;
const remote = '/data/local/tmp/weilan-progress-' + process.pid + '.json';
function progress() {
  const tree = JSON.parse(shell('uitest dumpLayout -p ' + remote + ' >/dev/null && cat ' + remote + '; rm -f ' + remote));
  const nodes = [tree];
  while (nodes.length) {
    const node = nodes.pop();
    if (node.attributes?.id === 'ui-fixture-title') {
      const match = /^QA (\d+):(\d+)$/.exec(node.attributes.text);
      if (!match || Number(match[1]) <= previousTick) throw new Error('Fixture not advancing');
      previousTick = Number(match[1]);
      return match[2];
    }
    nodes.push(...(node.children ?? []));
  }
  throw new Error('Endurance fixture is not visible');
}
for (let time = 0; time <= seconds; time += step) {
  await delay(Math.max(0, start + time * 1000 - performance.now()));
  if (pid() !== processId) throw new Error('Process changed. Start a new measurement.');
  const summary = shell('hidumper', '--mem', processId);
  const match = /^\s*TOTAL\s+(\d+)\s+/mi.exec(summary);
  if (!match || !Number(match[1])) throw new Error('Missing PSS total from hidumper.');
  const elapsed = Math.round(performance.now() - start);
  if (endurance) {
    const heap = /^\s*ark ts heap\s+(\d+)\s+/mi.exec(summary);
    if (!heap) throw new Error('Missing ArkTS heap data');
    const position = progress();
    if (pid() !== processId) throw new Error('Process changed while sampling');
    console.error([elapsed, processId, previousTick, position, heap[1]].join(','));
  }
  console.log(elapsed + ',' + match[1]);
}
