#!/usr/bin/env node
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import assert from 'node:assert/strict';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const sourceRoot = path.join(root, 'entry/src/main/ets');
const floatPath = path.join(root, 'entry/src/main/resources/base/element/float.json');
const manifestPath = path.join(root, 'docs/ui-size-exceptions.json');
function lexicalViews(source) {
  const clean = source.split('');
  const code = source.split('');
  let quote = null;
  let comment = null;
  for (let i = 0; i < source.length; i++) {
    const c = source[i], next = source[i + 1];
    if (comment) {
      if (c !== '\n') clean[i] = code[i] = ' ';
      if (comment === 'line' && c === '\n') comment = null;
      else if (comment === 'block' && c === '*' && next === '/') {
        clean[i + 1] = code[i + 1] = ' '; i++; comment = null;
      }
    } else if (quote) {
      if (c !== '\n') code[i] = ' ';
      if (c === '\\') { if (i + 1 < source.length) code[++i] = ' '; }
      else if (c === quote) quote = null;
    } else if (c === '/' && (next === '/' || next === '*')) {
      comment = next === '/' ? 'line' : 'block';
      clean[i] = clean[i + 1] = code[i] = code[i + 1] = ' '; i++;
    } else if (c === "'" || c === '"' || c === '`') {
      quote = c; code[i] = ' ';
    }
  }
  return { clean: clean.join(''), code: code.join('') };
}
function balancedEnd(code, start) {
  const stack = [];
  const closers = { '(': ')', '{': '}', '[': ']' };
  for (let i = start; i < code.length; i++) {
    const c = code[i];
    if (closers[c]) stack.push(closers[c]);
    else if (stack.at(-1) === c) { stack.pop(); if (!stack.length) return i + 1; }
  }
  return code.length;
}
function componentRanges(code) {
  const ranges = [];
  for (const m of code.matchAll(/\b(Text|Span|Button|TextInput|TextArea|SymbolGlyph|SymbolSpan|Search)\s*\(/g)) {
    let end = balancedEnd(code, code.indexOf('(', m.index));
    let next = end; while (/\s/.test(code[next] ?? '') && next < code.length) next++;
    if (code[next] === '{') end = balancedEnd(code, next);
    for (;;) {
      next = end; while (/\s/.test(code[next] ?? '') && next < code.length) next++;
      const method = /^\.\w+\s*\(/.exec(code.slice(next));
      if (!method) break;
      end = balancedEnd(code, next + method[0].lastIndexOf('('));
    }
    ranges.push({ start: m.index, end, type: m[1] });
  }
  return ranges;
}
// Small unit analysis for direct geometry helpers. Unknown runtime values remain dynamic;
// counts/literals are scalar, while resource/window dimensions carry a length unit.
function helperQuantity(expression) {
  let text = expression.trim();
  if (!text || text === 'undefined' || text === 'null') return { unit: 'empty', fixed: false, bad: false };
  while (text[0] === '(' && balancedEnd(text, 0) === text.length) text = text.slice(1, -1).trim();
  if (/^[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?$/.test(text)) {
    return { unit: Number(text) === 0 ? 'zero' : 'scalar', fixed: Number(text) !== 0, bad: false };
  }
  // Analyze branches independently; a count comparison must not conceal a fixed returned length.
  let conditionalDepth = 0, question = -1, colon = -1, nesting = 0;
  for (let i = 0; i < text.length; i++) {
    if ('([{'.includes(text[i])) conditionalDepth++;
    if (')]}'.includes(text[i])) conditionalDepth--;
    if (conditionalDepth !== 0) continue;
    if (text[i] === '?') { if (question < 0) question = i; else nesting++; }
    if (text[i] === ':' && question >= 0) { if (nesting === 0) { colon = i; break; } nesting--; }
  }
  if (question >= 0 && colon >= 0) {
    const yes = helperQuantity(text.slice(question + 1, colon)), no = helperQuantity(text.slice(colon + 1));
    return { unit: yes.unit === 'length' || no.unit === 'length' ? 'length' : 'scalar',
      fixed: yes.fixed || no.fixed, bad: yes.bad || no.bad ||
        (yes.unit === 'scalar' && yes.fixed) || (no.unit === 'scalar' && no.fixed) };
  }
  const split = operators => {
    let depth = 0;
    for (let i = text.length - 1; i >= 0; i--) {
      if (')]}'.includes(text[i])) depth++;
      if ('([{'.includes(text[i])) depth--;
      if (depth === 0 && operators.includes(text[i]) && i > 0) {
        const previous = text.slice(0, i).trimEnd().at(-1);
        if (previous && !'+-*/%?:('.includes(previous)) return i;
      }
    }
    return -1;
  };
  for (const operators of ['+-', '*/%']) {
    const index = split(operators);
    if (index < 0) continue;
    const left = helperQuantity(text.slice(0, index)), right = helperQuantity(text.slice(index + 1));
    const add = operators === '+-';
    const length = left.unit === 'length' || right.unit === 'length';
    const mixedFixed = add && length && ((left.unit === 'scalar' && left.fixed) || (right.unit === 'scalar' && right.fixed));
    const unit = !add && text[index] === '/' && left.unit === 'length' && right.unit === 'length'
      ? 'scalar' : length ? 'length' : 'scalar';
    return { unit, fixed: left.fixed || right.fixed, bad: left.bad || right.bad || mixedFixed };
  }
  const math = /^Math\.(min|max|ceil|floor|round|abs)\(([\s\S]*)\)$/.exec(text);
  if (math) {
    const parts = []; let depth = 0, start = 0;
    for (let i = 0; i <= math[2].length; i++) {
      const c = math[2][i];
      if ('([{'.includes(c ?? '\0')) depth++;
      if (')]}'.includes(c ?? '\0')) depth--;
      if (i === math[2].length || (c === ',' && depth === 0)) { parts.push(helperQuantity(math[2].slice(start, i))); start = i + 1; }
    }
    const length = parts.some(p => p.unit === 'length');
    return { unit: length ? 'length' : 'scalar', fixed: parts.some(p => p.fixed),
      bad: parts.some(p => p.bad) || (length && parts.some(p => p.unit === 'scalar' && p.fixed)) };
  }
  if (/^[\w.]+$/.test(text) && /(?:\.length|\brows?|\bgaps?|\bcolumns?|Count|Index|count)$/i.test(text)) {
    return { unit: 'scalar', fixed: false, bad: false };
  }
  return { unit: 'length', fixed: false, bad: false };
}

// A newline ends a return only when its expression cannot continue on the next line.
function returnExpressions(method) {
  const results = [];
  for (const token of method.matchAll(/\breturn[ \t]+/g)) {
    const begin = token.index + token[0].length;
    let depth = 0, end = begin;
    for (; end < method.length; end++) {
      const c = method[end];
      if (depth === 0 && (c === ';' || c === '}')) break;
      if (c === '(' || c === '[') depth++;
      if (c === ')' || c === ']') depth--;
      if (c === '\n' && depth === 0) {
        const before = method.slice(begin, end).trimEnd().at(-1) ?? '';
        const after = method.slice(end + 1).trimStart()[0] ?? '';
        if (!/[+*/%?.:<>=!&|,^(-]/.test(before) && !/[+*/%?.:<>=!&|,^([\-]/.test(after)) break;
      }
    }
    results.push({ expression: method.slice(begin, end), index: token.index });
  }
  return results;
}

function checkGeometryHelpers(code, add) {
  const scopes = [...code.matchAll(/\b(?:struct|class)\s+\w+[^\{]*\{/g)].map(m => {
    const start = code.indexOf('{', m.index); return { start, end: balancedEnd(code, start) };
  });
  const checked = new Set();
  for (const call of code.matchAll(/\.(?:width|height|minWidth|maxWidth|minHeight|maxHeight|borderRadius)\(\s*this\.(\w+)\(\s*\)\s*\)/g)) {
    const scope = scopes.filter(s => s.start <= call.index && call.index < s.end).sort((a,b) => (a.end-a.start)-(b.end-b.start))[0]
      ?? { start: 0, end: code.length };
    const key = scope.start + ':' + call[1];
    if (checked.has(key)) continue;
    checked.add(key);
    const body = code.slice(scope.start, scope.end);
    const declaration = new RegExp('\\b' + call[1] + '\\(\\s*\\)\\s*:\\s*[A-Za-z |]+\\s*\\{').exec(body);
    if (!declaration) continue;
    const start = scope.start + body.indexOf('{', declaration.index);
    const method = code.slice(start, balancedEnd(code, start));
    for (const returned of returnExpressions(method)) {
      const result = helperQuantity(returned.expression);
      if (result.bad || (result.unit === 'scalar' && result.fixed)) {
        add(start + returned.index, '尺寸辅助函数中的固定长度必须引用语义资源');
        break;
      }
    }
  }
}

export function checkSource(source, filename, resources) {
  const errors = [];
  const { clean, code } = lexicalViews(source);
  const components = componentRanges(code);
  const add = (index, message) => errors.push(`${filename}:${clean.slice(0, index).split('\n').length}: ${message}`);
  for (const match of clean.matchAll(/app\.float\.([a-zA-Z0-9_]+)/g)) {
    if (!resources.has(match[1])) add(match.index, `未定义尺寸资源 ${match[1]}`);
  }
  for (const match of code.matchAll(/\.(?:fontSize|lineHeight|width|height|borderRadius|padding|margin|radius|vp|fp|px)\(\s*(-?\d+(?:\.\d+)?)\s*[,)]/g)) {
    if (Number(match[1]) !== 0) add(match.index, '非零尺寸必须引用语义资源');
  }
  for (const match of code.matchAll(/(?:space|left|right|top|bottom|width|height|minWidth|maxWidth|minHeight|maxHeight|radius|offsetX|offsetY)\s*:\s*(-?\d+(?:\.\d+)?)\s*[,}]/g)) {
    if (Number(match[1]) !== 0) add(match.index, '对象内的非零尺寸必须引用资源');
  }
  for (const match of clean.matchAll(/\.(?:fontSize|lineHeight)\(\$r\('app\.float\.([^']+)'\)\)/g)) {
    const value = resources.get(match[1]);
    const owner = components.filter(c => c.start <= match.index && match.index < c.end).sort((a, b) => (a.end - a.start) - (b.end - b.start))[0];
    if (match[0].startsWith('.fontSize') && value && owner) {
      const expected = ['SymbolGlyph', 'SymbolSpan'].includes(owner.type) ? 'vp' : 'fp';
      if (!value.endsWith(expected)) add(match.index, `${owner.type} 的字号必须使用 ${expected}`);
    }
    if (match[0].startsWith('.lineHeight') && value && !value.endsWith('fp')) add(match.index, '文字行高必须使用 fp');
    if (match[1].startsWith('type_') && value && !value.endsWith('fp')) add(match.index, '文字字号必须使用 fp');
  }
  for (const match of clean.matchAll(/\.(?:fontSize|lineHeight|width|height|borderRadius|padding|margin|radius)\(\s*['"](-?\d+(?:\.\d+)?)(vp|fp)['"]/g)) {
    if (code[match.index] === '.' && Number(match[1]) !== 0) add(match.index, '单位字面量也必须引用资源');
  }
  checkGeometryHelpers(code, add);
  const conversions = [...code.matchAll(/\.px2vp\(/g)].map(m => ({ start: m.index, end: balancedEnd(code, code.indexOf('(', m.index)) }));
  for (const match of code.matchAll(/\.getNumber\(/g)) {
    const end = balancedEnd(code, code.indexOf('(', match.index));
    if (!conversions.some(c => c.start < match.index && c.end > end)) add(match.index, '尺寸 getNumber 返回 PX，必须在读取边界转换为 VP');
  }
  for (const match of clean.matchAll(/(?:space|left|right|top|bottom|width|height|minWidth|maxWidth|minHeight|maxHeight|radius|offsetX|offsetY)\s*:\s*['"](-?\d+(?:\.\d+)?)(vp|fp)['"]/g)) {
    if (code[match.index]?.trim() && Number(match[1]) !== 0) add(match.index, '对象内的单位字面量必须引用资源');
  }
  return errors;
}
function walk(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap(entry => {
    const full = path.join(dir, entry.name);
    return entry.isDirectory() ? walk(full) : (entry.name.endsWith('.ets') ? [full] : []);
  });
}
function check() {
  const data = JSON.parse(fs.readFileSync(floatPath, 'utf8')).float;
  const resources = new Map();
  const errors = [];
  const exceptions = JSON.parse(fs.readFileSync(manifestPath, 'utf8')).resources;
  const standardPrefixes = /^(space_\d+|type_(title|section|body|secondary|metadata|compact)_(size|line_height)|page_gutter|content_card_(padding|gap)|list_card_(padding|gap)|section_gap|label_gap|icon_text_gap|avatar_text_gap|radius_(tag|media|control|list_card|content_card|overlay)|control_min_height|icon_button_(size|radius)|input_min_height|search_(min_height|title_height)|row_(single|double|social)_min_height|avatar_(title|comment|list|profile)_size|icon_(navigation|primary|disclosure|hero)_size|badge_(size|radius|compact_size|compact_radius|padding|compact_padding)|progress_size)$/;
  for (const item of data) {
    if (resources.has(item.name)) errors.push(`重复尺寸资源 ${item.name}`);
    resources.set(item.name, item.value);
    const unit = item.name.startsWith('type_') ? 'fp' : 'vp';
    if (!new RegExp(`^-?\\d+(?:\\.\\d+)?${unit}$`).test(item.value)) errors.push(`${item.name}: 必须显式使用 ${unit}`);
    if (item.name.startsWith('type_') && ![11, 12, 14, 16, 18, 20, 24, 26, 28].includes(parseFloat(item.value))) errors.push(`${item.name}: 非规范文字尺度`);
    if (!standardPrefixes.test(item.name) && !exceptions[item.name]) errors.push(`${item.name}: 组件例外未登记`);
  }
  const files = walk(sourceRoot);
  for (const file of files) errors.push(...checkSource(fs.readFileSync(file, 'utf8'), path.relative(root, file), resources));
  for (const name of Object.keys(exceptions)) if (!resources.has(name)) errors.push(`失效的例外登记 ${name}`);
  if (errors.length) {
    process.stderr.write(errors.join('\n') + '\n');
    process.exitCode = 1;
  } else console.log(`UI 规范检查通过：${files.length} 个 ArkTS 文件，${resources.size} 个尺寸资源。`);
}
function selfTest() {
  const resources = new Map([['type_body_size', '16fp'], ['type_body_line_height', '24fp'], ['bad_line', '20vp'], ['space_20', '20vp'], ['icon_primary_size', '20vp']]);
  assert.equal(checkSource("Text('示例').fontSize($r('app.float.type_body_size')).lineHeight($r('app.float.type_body_line_height')).padding(0).width('100%')", 'valid.ets', resources).length, 0);
  assert.equal(checkSource("Row().padding({ left: 16, right: 0 })", 'bad.ets', resources).length, 1);
  assert.equal(checkSource("Text('示例').fontSize(13)", 'bad.ets', resources).length, 1);
  assert.equal(checkSource("Text('示例').lineHeight($r('app.float.bad_line'))", 'bad.ets', resources).length, 1);
  assert.equal(checkSource("Row().height($r('app.float.missing'))", 'bad.ets', resources).length, 1);
  assert.equal(checkSource("Row().height(runtimeHeight).width('78%') // .height(99)", 'valid.ets', resources).length, 0);
  assert.equal(checkSource("Text('https://example.com').width(12)", 'bad.ets', resources).length, 1);
  assert.equal(checkSource("Text('说明 .height(13) 不应当作代码')", 'valid.ets', resources).length, 0);
  assert.equal(checkSource("Row().height('12vp')", 'bad.ets', resources).length, 1);
  assert.equal(checkSource("return manager.getNumber(id);", 'bad.ets', resources).length, 1);
  assert.equal(checkSource("return ui.px2vp(manager.getNumber(id));", 'valid.ets', resources).length, 0);
  assert.equal(checkSource('Row({ space: 13 })', 'bad.ets', resources).length, 1);
  assert.equal(checkSource("Row().padding({ left: '13vp' })", 'bad.ets', resources).length, 1);
  assert.equal(checkSource("Text('x').fontSize($r('app.float.space_20'))", 'bad.ets', resources).length, 1);
  assert.equal(checkSource("SymbolGlyph(icon).fontSize($r('app.float.icon_primary_size'))", 'valid.ets', resources).length, 0);
  assert.equal(checkSource("SymbolGlyph(icon).fontSize($r('app.float.type_body_size'))", 'bad.ets', resources).length, 1);
  assert.equal(checkSource('const h = ui.px2vp(value) + manager.getNumber(id);', 'bad.ets', resources).length, 1);
  assert.ok(checkSource('private h(): number { return rows * 96 + gaps * 4; } build() { Row().height(this.h()) }',
    'bad-helper.ets', resources).some(message => message.includes('辅助函数')));
  assert.equal(checkSource('private h(): number { return this.windowHeight * 0.5; } build() { Row().height(this.h()) }',
    'valid-helper.ets', resources).length, 0);
  console.log('UI 检查器自测通过：硬编码、缺失资源、错误单位、合法零值/百分比/运行时尺寸。');
}
if (process.argv.includes('--self-test')) selfTest();
else if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) check();
