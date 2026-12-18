import { test } from 'node:test';
import assert from 'node:assert/strict';
import { inspectEnglishTitle, inspectLayout, inspectPlaybackControls } from '../check-native-layout.mjs';

function tree(column, count = 4, checked = 'false') {
  const node = (type, bounds, more) => ({ attributes: { type, bounds, ...more }, children: [] });
  const root = node('GridRow', '[0,80][1200,1600]');
  root.children.push(node('GridCol', column));
  for (let index = 0; index < count; index++) {
    root.children.push(node('Toggle', '[890,100][960,144]', { checked, checkable: 'true', clickable: 'true' }));
  }
  return root;
}
test('accepts centered compact, medium and expanded grids', () => {
  for (const [span, inset] of [[12,0], [10,102], [8,205]]) {
    const report = inspectLayout(tree('[' + inset + ',80][' + (1200-inset) + ',1600]'), 'privacy', span);
    assert.equal(report.switches, 4);
  }
});
test('rejects displaced columns, incorrect spans, missing controls and unexposed states', () => {
  const col = '[205,80][995,1600]';
  for (const sample of [tree('[240,80][1030,1600]'), tree('[0,80][1200,1600]'), tree(col, 3), tree(col, 4, '')]) {
    assert.throws(() => inspectLayout(sample, 'privacy', 8));
  }
});

test('requires both seek bars and rejects a collapsed long-duration slider', () => {
  const refresh = { id: 'home_refresh', bounds: '[905,266][1054,415]' };
  const inline = { type: 'Slider', bounds: '[343,476][738,611]' };
  const collapsed = { type: 'Slider', bounds: '[442,625][477,760]' };
  const usable = { type: 'Slider', bounds: '[442,625][690,760]' };
  assert.throws(() => inspectPlaybackControls([refresh, inline]), /Missing/);
  assert.throws(() => inspectPlaybackControls([refresh, inline, collapsed]), /narrower/);
  inspectPlaybackControls([refresh, inline, usable]);
});

test('English narrow title reserves space even when the accessibility name is complete', () => {
  const button = (text, bounds) => ({ type: 'Button', text, bounds });
  const more = { id: 'home_actions', bounds: '[272,0][316,44]' };
  const hot = button('Hot', '[116,0][228,44]');
  inspectEnglishTitle([button('Following', '[4,0][116,44]'), hot, more]);
  assert.throws(() => inspectEnglishTitle([button('Following', '[4,0][70,44]'), hot, more]), /Insufficient/);
  assert.throws(() => inspectEnglishTitle([button('Following', '[4,0][130,44]'), hot, more]), /Insufficient/);
});
