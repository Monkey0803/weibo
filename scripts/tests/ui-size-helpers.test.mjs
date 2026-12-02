import { test } from 'node:test';
import assert from 'node:assert/strict';
import { checkSource } from '../check-ui-spec.mjs';
test('dimension helpers cannot hide literal tile heights and gaps', () => {
  const source = `private gridHeight(): number { return Math.ceil(this.count / 3) * 96 + Math.max(0, this.rows - 1) * 4; }
  build() { Grid() {}.height(this.gridHeight()) }`;
  assert.ok(checkSource(source,'fixture.ets',new Map()).some(message=>message.includes('辅助函数')));
});
test('runtime dimensions and semantic resources remain valid in helpers', () => {
  const source = `private gridHeight(): number { return AdaptiveLayoutMetrics.attachmentGridHeight(this.count, 3, this.tileVp, this.gapVp); }
  build() { Grid() {}.height(this.gridHeight()) }`;
  assert.deepEqual(checkSource(source,'fixture.ets',new Map()),[]);
});

test('helpers reject additive lengths, signed constants, and fixed Math bounds', () => {
  for (const expr of ['this.tileVp + 1','this.tileVp - 4','-96','Math.max(96, this.tileVp)']) {
    assert.ok(checkSource(`private h(): number { return ${expr}; } build() { Row().height(this.h()) }`,'fixture.ets',new Map()).length,expr);
  }
});
test('lengths may be multiplied by counts and ratios in either operand order', () => {
  for (const expr of ['this.tileVp * 2','0.5 * this.windowHeight','this.windowHeight * 0.5']) {
    assert.deepEqual(checkSource(`private h(): number { return ${expr}; } build() { Row().height(this.h()) }`,'fixture.ets',new Map()),[],expr);
  }
});
test('same-name helpers are resolved within their component', () => {
  const source = 'struct A { private h(): number { return this.heightVp; } build() { Row().height(this.h()) } } '+
    'struct B { private h(): number { return 96; } build() { Row().height(this.h()) } }';
  assert.equal(checkSource(source,'fixture.ets',new Map()).length,1);
});

test('signed ratios are independent of spacing', () => {
  for (const expr of ['this.tileVp * +0.5','this.tileVp / -2','this.tileVp * (+0.5)']) {
    assert.deepEqual(checkSource(`private h(): number { return ${expr}; } build() { Row().height(this.h()) }`,'fixture.ets',new Map()),[],expr);
  }
});
test('conditional, scientific and semicolon-free constants remain fixed dimensions', () => {
  for (const statement of ['return this.count > 0 ? 96 : 0;','return 96\n','return 96e0;']) {
    assert.ok(checkSource(`private h(): number { ${statement} } build() { Row().height(this.h()) }`,'fixture.ets',new Map()).length,statement);
  }
});

test('multiline return expressions keep length constraints', () => {
  for (const expr of ['this.tileVp\n + 4', 'Math.max(\n96, this.tileVp\n)', 'this.count > 0\n ? 96 : 0']) {
    assert.ok(checkSource(`private h(): number { return ${expr}; } build() { Row().height(this.h()) }`,'fixture.ets',new Map()).length,expr);
  }
  assert.deepEqual(checkSource('private h(): number { return this.tileVp\n * 0.5; } build() { Row().height(this.h()) }','fixture.ets',new Map()),[]);
});
