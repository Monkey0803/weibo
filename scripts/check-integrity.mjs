import { readFileSync, globSync } from 'node:fs';
import { resolve } from 'node:path';
import { checkDependencies } from './check-dependencies.mjs';

const issues = new Set();
const read = path => readFileSync(path, 'utf8');
function strings(locale) {
  const result = new Map();
  for (const { name, value } of JSON.parse(read(`entry/src/main/resources/${locale}/element/string.json`)).string) {
    if (result.has(name)) issues.add(`${locale} duplicate ${name}`);
    result.set(name, (value.match(/%(?:\d+\$)?[dsf]/g) ?? []).join(','));
  }
  return result;
}
const base = strings('base');
const zh = strings('zh_CN');
for (const key of new Set([...base.keys(), ...zh.keys()])) {
  if (base.get(key) !== zh.get(key)) issues.add(`Translation missing or placeholders differ: ${key}`);
}

const files = new Map(globSync('entry/src/main/ets/**/*.ets').map(file => [resolve(file), read(file)]));
for (const issue of checkDependencies(files, resolve('entry/src/main/ets'))) issues.add(issue);
for (const [file, source] of files) {
  for (const [, key] of source.matchAll(/\$r\(['"]app\.string\.(\w+)['"]/g)) {
    if (!base.has(key)) issues.add(`Missing resource ${key} in ${file}`);
  }
}
for (const issue of issues) console.error(issue);
console.log(`${files.size} modules, ${base.size} strings, ${issues.size} issues`);
if (issues.size) process.exitCode = 1;
