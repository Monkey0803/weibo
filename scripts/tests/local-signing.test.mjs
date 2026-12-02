import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
const require = createRequire(import.meta.url);
const applyLocalSigning = require('../../hvigor/local-signing.cjs');
test('local signing changes only signing fields and does not rewrite the profile', () => {
  const dir = mkdtempSync(join(tmpdir(), 'weibo-signing-'));
  try {
    const file = join(dir, 'local.json');
    writeFileSync(file, JSON.stringify({ signingConfigs: [{name:'local',type:'HarmonyOS',material:{}}], productSigning: {default:'local'} }));
    const original = {app:{signingConfigs:[],products:[{name:'default',targetSdkVersion:'26.0.0'}]},modules:[{name:'entry'}]};
    const result = applyLocalSigning(original, file);
    assert.equal(result.app.products[0].signingConfig,'local');
    assert.equal(result.app.products[0].targetSdkVersion,'26.0.0');
    assert.equal(original.app.products[0].signingConfig,undefined);
    assert.deepEqual(result.modules,original.modules);
    assert.equal(applyLocalSigning(original, join(dir,'missing.json')), original);
  } finally { rmSync(dir,{recursive:true,force:true}); }
});

test('malformed local signing intent fails closed without revealing input values', () => {
  const dir = mkdtempSync(join(tmpdir(), 'weibo-signing-'));
  try {
    const file = join(dir, 'local.json');
    const profile = {app:{products:[{name:'default'}]}};
    for (const mapping of ['secret-path', {defualt:'secret-path'}, {}, {default:'missing'}]) {
      writeFileSync(file, JSON.stringify({signingConfigs:[{name:'local',material:{}}],productSigning:mapping}));
      assert.throws(() => applyLocalSigning(profile,file), error => !error.message.includes('secret-path'));
    }
    writeFileSync(file, '{ "secret-path": ');
    assert.throws(() => applyLocalSigning(profile,file), error => !error.message.includes('secret-path'));
  } finally { rmSync(dir,{recursive:true,force:true}); }
});
