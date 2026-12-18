import { globSync, readFileSync } from 'node:fs';
import { basename } from 'node:path';

export function registrationIssues(source, suites) {
  const clean = source.replace(/\/\*[\s\S]*?\*\/|\/\/[^\n]*/g, '');
  const imports = [...clean.matchAll(/import\s+(\w+)(?:\s*,\s*\{([^}]+)\})?\s+from\s+['"]\.\/(\w+\.test)['"]/g)];
  const body = clean.split(/export\s+default\s+function\s+testsuite\s*\(\s*\)\s*(?::\s*void\s*)?\{/)[1]?.split('}')[0] ?? '';
  const issues = [];
  for (const [file, extra] of suites) {
    const names = imports.filter(match => match[3] === file);
    if (names.length !== 1) {
      issues.push(file + ': expected one import');
      continue;
    }
    const named = (names[0][2] ?? '').split(',').map(name => name.trim());
    for (const name of [names[0][1], ...extra]) {
      if (name !== names[0][1] && !named.includes(name)) issues.push(file + ': missing import ' + name);
      const calls = body.match(new RegExp('(?:^|[;\\n])\\s*' + name + '\\s*\\(\\s*\\)', 'g'));
      if (calls?.length !== 1) issues.push(file + ': expected one invocation of ' + name);
    }
  }
  return issues;
}

if (import.meta.main) {
  const root = 'entry/src/ohosTest/ets/test';
  const suites = globSync(root + '/*.test.ets').filter(path => basename(path) !== 'List.test.ets').map(path => {
    const extra = [...readFileSync(path, 'utf8').matchAll(/^export function (\w+)Test\s*\(/gm)].map(m => m[1] + 'Test');
    return [basename(path, '.ets'), extra];
  });
  const issues = registrationIssues(readFileSync(root + '/List.test.ets', 'utf8'), suites);
  for (const issue of issues) console.error(issue);
  console.log(suites.length + ' suites, ' + issues.length + ' registration issues');
  if (issues.length || !suites.length) process.exitCode = 1;
}
