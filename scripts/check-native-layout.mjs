import { readFileSync } from 'node:fs';
import { join } from 'node:path';

function bounds(node) {
  const values = node?.bounds?.match(/-?\d+/g)?.map(Number);
  if (values?.length !== 4 || values[2] <= values[0] || values[3] <= values[1]) throw new Error('Invalid bounds');
  return values;
}

// The fixture refresh or overflow button uses the same 44vp target at every simulated density.
export function inspectPlaybackControls(nodes) {
  const actions = nodes.filter(node => node.id === 'home_refresh' || node.id === 'home_actions');
  if (actions.length !== 1) throw new Error('Expected one home action anchor');
  const anchor = bounds(actions[0]);
  const sliders = nodes.filter(node => node.type === 'Slider').map(bounds);
  if (sliders.length !== 2) throw new Error('Missing inline or fullscreen slider');
  for (const [left, , right] of sliders) {
    if (right - left < anchor[2] - anchor[0]) throw new Error('Playback slider narrower than one touch target');
  }
}

export function inspectEnglishTitle(nodes) {
  const slot = bounds(nodes.find(node => node.type === 'Button' && node.text === 'Following'));
  const hot = bounds(nodes.find(node => node.type === 'Button' && node.text === 'Hot'));
  const more = bounds(nodes.find(node => node.id === 'home_actions'));
  // A full accessibility name can still be ellipsized visually. Check the actual allocated slot too.
  if (slot[2] > hot[0] || hot[2] > more[0] || slot[2] - slot[0] < 2 * (more[2] - more[0])) {
    throw new Error('Insufficient room for English feed segments');
  }
}

export function inspectLayout(root, screen, columns) {
  if (![8, 10, 12].includes(columns)) throw new Error('Expected a grid span of 8, 10 or 12');
  const nodes = [];
  function visit(node) {
    nodes.push(node.attributes);
    node.children.forEach(visit);
  }
  visit(root);
  const row = bounds(nodes.find(a => a.type === 'GridRow'));
  const col = bounds(nodes.find(a => a.type === 'GridCol'));
  const left = col[0] - row[0];
  const right = row[2] - col[2];
  const fraction = (col[2] - col[0]) / (row[2] - row[0]);
  // The gutter is inside the row but outside the span at each side.
  if (Math.abs(left - right) > 2 || left < 0 || right < 0 || Math.abs(fraction - columns/12) > 0.02) {
    throw new Error('Unexpected responsive layout: ' + screen);
  }
  const switches = nodes.filter(a => a.type === 'Toggle');
  if (screen === 'privacy' && switches.length !== 4) throw new Error('Missing privacy controls');
  for (const control of switches) {
    const rect = bounds(control);
    if (rect[0] < col[0] || rect[2] > col[2] || control.clickable !== 'true' || control.checkable !== 'true' ||
        !['true','false'].includes(control.checked)) throw new Error('Invalid switch bounds or state: ' + screen);
  }
  return { screen, row, col, switches: switches.length };
}

if (import.meta.main) {
  const [, , directory, span] = process.argv;
  const load = file => JSON.parse(readFileSync(join(directory, file), 'utf8'));
  const manifest = load('manifest.json');
  if (!manifest.length || manifest.some(item => !item.nativeWindow)) throw new Error('Expected native-window captures');
  console.log(JSON.stringify(manifest.map(item => inspectLayout(load(item.layout), item.screen, Number(span))), null, 2));
}
