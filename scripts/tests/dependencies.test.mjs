import test from 'node:test';
import assert from 'node:assert/strict';
import { resolve } from 'node:path';
import { checkDependencies } from '../check-dependencies.mjs';

const root = resolve('ets');
function inspect(files) {
  return [...checkDependencies(new Map(Object.entries(files).map(([key, text]) => [resolve(root, key), text])), root)];
}

test('resolves directory reexports, explicit extensions and SDK imports', () => {
  assert.deepEqual(inspect({
    'views/A.ets': "export { B } from '../service/B';",
    'service/B/index.ets': "import { C } from '../../model/C.ets';",
    'model/C.ets': "import { common } from '@kit.AbilityKit';"
  }), []);
});

test('reports reverse edges, cycles and missing modules independently', () => {
  const issues = inspect({
    'service/A.ets': "export {\n B\n} from '../viewmodel/B';",
    'viewmodel/B.ets': "import '../service/A';\nimport './Missing';"
  });
  assert.equal(issues.length, 3);
  for (const label of ['Cycle:', 'Reverse dependency:', 'Unresolved import:']) {
    assert.ok(issues.some(message => message.startsWith(label)));
  }
});
