import { test } from 'node:test';
import assert from 'node:assert/strict';
import { registrationIssues } from '../check-test-registration.mjs';

const suites = [['Example.test', ['extraTest']]];
const registry = "import example, { extraTest } from './Example.test';\nexport default function testsuite() { example(); extraTest(); }";
test('default and named Hypium suites are registered once', () => {
  assert.deepEqual(registrationIssues(registry, suites), []);
});
test('missing imports, commented calls and duplicate calls fail', () => {
  for (const source of [registry.replace('Example.test', 'Other.test'), registry.replace('example();', '/* example(); */'),
    registry.replace('extraTest();', 'extraTest(); extraTest();'), registry.replace(', { extraTest }', '')]) {
    assert.ok(registrationIssues(source, suites).length);
  }
});
