#!/usr/bin/env node
// Build a temporary native test page, restore its sources, then capture real ArkUI views.
import { inspectEnglishTitle, inspectPlaybackControls } from './check-native-layout.mjs';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';
const here = path.dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
const option = (key, fallback) => { const i = args.indexOf(key); return i < 0 ? fallback : args[i + 1]; };
const project = path.resolve(option('--project', path.join(here, '..')));
const nativeWindow = args.includes('--native-window');
if (nativeWindow && args.includes('--matrix')) throw new Error('Use --native-window separately from the density matrix');
const phase = option('--phase', 'after');
const out = path.resolve(option('--output', path.join(project, 'ui-evidence', phase)));
const device = option('--device', '127.0.0.1:5555');
fs.mkdirSync(out, { recursive: true });
const run = (cmd, argv, options = {}) => execFileSync(cmd, argv, { encoding: 'utf8', timeout: 30000, ...options });
const hdc = argv => run('hdc', ['-t', device, ...argv]);
const runId = randomUUID().replaceAll('-', '');
const requireOutput = (result, expected) => {
  if (!result.includes(expected)) throw new Error('HDC did not confirm ' + expected + ': ' + result.slice(0, 250));
  return result;
};
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const env = { ...process.env, DEVECO_SDK_HOME: '/Applications/DevEco-Studio.app/Contents/sdk',
  JAVA_HOME: '/Applications/DevEco-Studio.app/Contents/jbr/Contents/Home',
  PATH: '/Applications/DevEco-Studio.app/Contents/tools/node/bin:' + process.env.PATH };
const hvigor = '/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw';
function build(target, logName) {
  const fd = fs.openSync(path.join(out, logName), 'w');
  try { run(hvigor, ['--mode', 'module', '-p', `module=entry@${target}`, '-p', 'product=default', 'assembleHap', '--no-daemon'],
    { cwd: project, env, timeout: 180000, stdio: ['ignore', fd, fd] }); }
  finally { fs.closeSync(fd); }
}
const fixtureDir = option('--fixture-dir', '');
const targets = ['default', 'ohosTest'];
const hap = target => path.join(project, 'entry/build/default/outputs', target, `entry-${target}-signed.hap`);
if (!fixtureDir) {
  const testPage = path.join(project, 'entry/src/ohosTest/ets/testability/pages/Index.ets');
  const testAbility = path.join(project, 'entry/src/ohosTest/ets/testability/TestAbility.ets');
  const originals = new Map([testPage, testAbility].map(file => [file, fs.readFileSync(file)]));
  let fixture = fs.readFileSync(path.join(here, 'ui-spec-fixtures/Index.ets'), 'utf8');
  if (fs.existsSync(path.join(project, 'entry/src/main/ets/common/styles/AppTypographyMetrics.ets'))) {
    fixture = fixture.replace('// UI_METRICS_IMPORT', "import { appTypographyMetrics } from '../../../../main/ets/common/styles/AppTypographyMetrics';")
      .replace('// UI_METRICS_SETUP', "appTypographyMetrics.fontScale = AppStorage.get<number>('ui-scale') ?? 1;");
  }
  try {
    fs.writeFileSync(testPage, fixture);
    fs.copyFileSync(path.join(here, 'ui-spec-fixtures/TestAbility.ets'), testAbility);
    build('default', 'main-build.log');
    build('ohosTest', 'fixture-build.log');
  } finally {
    for (const [file, content] of originals) fs.writeFileSync(file, content);
  }
  console.log(`${phase}: fixture built; original test sources restored`);
  if (args.includes('--build-only')) {
    for (const target of targets) fs.copyFileSync(hap(target), path.join(out, target + '.hap'));
  }
} else if (args.includes('--build-only')) {
  throw new Error('Choose either a new build or a previously built fixture directory');
}
if (args.includes('--build-only')) process.exit(0);
const screenNames = ['resume','card','search-history','offline','feed-offline','groups','group-feed','controls','feed','search','hot','entity','profile','profile-page','mine','detail','reposts','social',
  'dm','thread','notifications','compose','accounts','login','settings','appearance','privacy','reading','image','image-tab',
  'video','media','veil','components','empty','error'];
const only = option('--screens', '');
if (only && only.split(',').some(screen => !screenNames.includes(screen))) throw new Error('Unknown screen');
const scenarios = (only ? only.split(',') : screenNames).map(screen => ({ screen, width: nativeWindow ? 0 : 440, scale: 1, mode: 'light', language: 'zh', color: 'pink', background: 'plain' }));
if (args.includes('--matrix')) {
  for (const screen of ['resume','card','search-history','offline','feed-offline','groups','group-feed','controls','feed','profile','dm','settings','privacy','reading','detail','components','compose']) {
    for (const scale of [1.3,1.75]) scenarios.push({ screen, width: 320, scale, mode: 'light', language: 'zh' });
    scenarios.push({ screen, width: 440, scale: 1.75, mode: 'dark', language: 'zh' });
  }
  for (const width of [599,600,839,840,1024]) {
    for (const screen of ['controls','feed','settings','dm']) scenarios.push({ screen, width, scale: 1, mode: 'light', language: 'zh' });
  }
  for (const scale of [1, 1.3]) scenarios.push({ screen: 'controls', width: 320, scale, mode: 'light', language: 'en' });
  scenarios.push({ screen: 'controls', width: 320, scale: 1.75, mode: 'dark', language: 'en' });
  for (const screen of ['resume','card','search-history','offline','feed-offline','groups','group-feed','controls','settings','privacy','reading','detail','components','compose','profile']) scenarios.push({ screen, width: 320, scale: 1.75, mode: 'light', language: 'en' });
  for (const screen of ['controls','feed','dm','profile']) scenarios.push({ screen, width: 440, scale: 1, mode: 'light', language: 'zh', color: 'blue', background: 'photo' });
}
const language = option('--language', '');
if (only || language) {
  const requested = new Set(only ? only.split(',') : screenNames);
  for (let index = scenarios.length - 1; index >= 0; index--) {
    const scenario = scenarios[index];
    if (!requested.has(scenario.screen) || (language && scenario.language !== language)) scenarios.splice(index, 1);
  }
}
if (!scenarios.length) throw new Error('No matching scenarios. English cases require --matrix.');
function flatten(node) { return [node, ...(node.children ?? []).flatMap(flatten)]; }
function dump(name) {
  const remote = `/data/local/tmp/weibo-ui-${runId}-${name}.json`;
  requireOutput(hdc(['shell','uitest','dumpLayout','-p',remote]), 'DumpLayout saved to:');
  const local = path.join(out, name + '.json');
  requireOutput(hdc(['file','recv',remote,local]), 'FileTransfer finish');
  return JSON.parse(fs.readFileSync(local,'utf8'));
}
const missions = hdc(['shell','aa','dump','-l']);
const foreground = [...missions.matchAll(/bundle name \[([^\]]+)\][\s\S]*?state #(FOREGROUND|BACKGROUND)/g)].find(match => match[2] === 'FOREGROUND')?.[1];
const results = [];
try {
  for (const target of targets) {
    const file = fixtureDir ? path.resolve(fixtureDir, target + '.hap') : hap(target);
    requireOutput(hdc(['install','-r', file]), 'install bundle successfully');
  }
  for (const scenario of scenarios) {
    const s = { color: 'pink', background: 'plain', ...scenario };
    const id = `${s.screen}-${s.width}-${s.scale}-${s.mode}-${s.language}-${s.color}-${s.background}`;
    hdc(['shell','aa','force-stop','com.example.weibo']);
    requireOutput(hdc(['shell','aa','start','-b','com.example.weibo','-m','entry_test','-a','TestAbility',
      '--ps','uiScreen',s.screen,'--pi','uiWidth',String(s.width),'--ps','uiScale',String(s.scale),
      '--ps','uiMode',s.mode,'--ps','uiLanguage',s.language,'--ps','uiColor',s.color,'--ps','uiBackground',s.background,
      '--ps','uiConfig',id]), 'start ability successfully.');
    let tree;
    let ready = false;
    for (let attempt = 0; attempt < 8; attempt++) {
      await sleep(250);
      tree = dump(id);
      if (flatten(tree).some(n => n.attributes?.id === 'ui-fixture-title' && n.attributes.text === `UI SPEC · ${s.screen} ${id}`)) { ready = true; break; }
    }
    if (!ready) throw new Error(`Fixture not foreground: ${id}`);
    if (s.screen === 'reading') {
      let toggle;
      for (let attempt = 0; attempt < 4; attempt++) {
        const nodes = flatten(tree);
        toggle = nodes.find(n => n.attributes?.id === 'reading_saved_toggle');
        const scroll = nodes.find(n => n.attributes?.type === 'Scroll' && n.attributes.scrollable === 'true');
        if (!scroll) break;
        const [left, top, right, bottom] = scroll.attributes.bounds.match(/-?\d+/g).map(Number);
        if (toggle && Number(toggle.attributes.bounds.match(/-?\d+/g)[3]) < bottom) break;
        if (attempt === 3) break;
        const x = String(Math.floor((left + right) / 2));
        const inset = Math.floor((bottom - top) / 4);
        hdc(['shell','uitest','uiInput','swipe',x,String(bottom - inset),x,String(top + inset),'1200']);
        await sleep(550);
        tree = dump(id);
      }
      if (!toggle) throw new Error('Missing saved posts toggle');
      const [left, top, right, bottom] = toggle.attributes.bounds.match(/\d+/g).map(Number);
      hdc(['shell', 'uitest', 'uiInput', 'click', String(Math.floor((left + right) / 2)), String(Math.floor((top + bottom) / 2))]);
    }
    // Let native image/font/configuration callbacks settle, then keep matching tree + screenshot.
    await sleep(250);
    tree = dump(id);
    if (!flatten(tree).some(n => n.attributes?.id === 'ui-fixture-title' && n.attributes.text === `UI SPEC · ${s.screen} ${id}`)) throw new Error('Scene changed before screenshot');
    const imagePath = path.join(out, id + '.jpeg');
    const remoteImage = `/data/local/tmp/weibo-ui-${runId}-${id}.jpeg`;
    const started = Date.now();
    requireOutput(hdc(['shell','snapshot_display','-f',remoteImage]), 'success: snapshot');
    requireOutput(hdc(['file','recv',remoteImage,imagePath]), 'FileTransfer finish');
    const bytes = fs.readFileSync(imagePath);
    if (fs.statSync(imagePath).mtimeMs < started - 2000 || bytes.length < 1000 || bytes[0] !== 255 || bytes[1] !== 216 || bytes.at(-2) !== 255 || bytes.at(-1) !== 217) throw new Error('Missing, stale or invalid JPEG');
    const flat = flatten(tree);
    if (s.screen === 'controls') {
      const attributes = flat.map(node => node.attributes);
      inspectPlaybackControls(attributes);
      if (s.language === 'en' && s.width === 320) inspectEnglishTitle(attributes);
    }
    const text = flat.map(n => n.attributes?.text ?? '').filter(Boolean);
    results.push({ ...s, id, screenshot: path.basename(imagePath), layout: id + '.json',
      nativeWindow, contentWidthVp: nativeWindow ? null : s.width, windowDensityCapped: !nativeWindow && s.width < 330, textCount: text.length, loading: flat.some(n => n.attributes?.type === 'LoadingProgress'),
      containsErrorOrEmptyCopy: text.some(t => /暂无|不可用|失败|没有|unavailable|empty|failed/i.test(t)) });
    fs.writeFileSync(path.join(out,'manifest.json'),JSON.stringify(results,null,2)+'\n');
    console.log(`${phase}: ${id} captured (${results.length}/${scenarios.length})`);
  }
} finally {
  if (foreground && foreground !== 'com.example.weibo') {
    try { hdc(['shell','aa','start','-b',foreground,'-a','EntryAbility']); }
    catch { console.warn('Could not restore original foreground application'); }
  }
}
console.log(`${phase}: ${results.length} native screenshots saved to ${out}`);
