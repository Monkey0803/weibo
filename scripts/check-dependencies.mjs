import { dirname, relative, resolve, sep } from 'node:path';

const layers = ['model', 'service', 'viewmodel', 'views', 'pages'];

export function checkDependencies(files, root) {
  const issues = new Set();
  const visited = new Set();
  const stack = new Set();
  const name = file => relative(root, file);
  const layer = file => layers.indexOf(name(file).split(sep)[0]);

  function check(file) {
    if (stack.has(file)) {
      const chain = [...stack];
      issues.add('Cycle: ' + chain.slice(chain.indexOf(file)).concat(file).map(name).join(' -> '));
      return;
    }
    if (visited.has(file)) return;
    visited.add(file);
    stack.add(file);
    const imports = /^\s*(?:import|export)\s+(?:[^;'"]*?\bfrom\s*)?['"](\.[^'"]+)['"]/gm;
    for (const [, path] of files.get(file).matchAll(imports)) {
      const target = resolve(dirname(file), path);
      const dependency = [target, target + '.ets', resolve(target, 'index.ets')].find(key => files.has(key));
      if (!dependency) {
        issues.add(`Unresolved import: ${name(file)} -> ${path}`);
        continue;
      }
      if (layer(file) >= 0 && layer(dependency) > layer(file)) {
        issues.add(`Reverse dependency: ${name(file)} -> ${name(dependency)}`);
      }
      check(dependency);
    }
    stack.delete(file);
  }
  for (const file of files.keys()) check(file);
  return issues;
}
