const { existsSync, readFileSync } = require('node:fs');

/** Inject machine-local signing into the in-memory profile, never the tracked JSON5. */
module.exports = function applyLocalSigning(profile, file) {
  if (!existsSync(file)) return profile;
  let local;
  try { local = JSON.parse(readFileSync(file, 'utf8')); }
  catch { throw new Error('Invalid local signing JSON; check build-profile.local.json (values hidden)'); }
  if (!local || !Array.isArray(local.signingConfigs) || !local.productSigning ||
      typeof local.productSigning !== 'object' || Array.isArray(local.productSigning) ||
      local.signingConfigs.some(config => !config || typeof config.name !== 'string' || !config.material)) {
    throw new Error('Invalid local signing structure (values hidden)');
  }
  const names = Object.keys(local.productSigning);
  if (names.length === 0 || names.some(name => !profile.app.products.some(product => product.name === name))) {
    throw new Error('Local signing product mapping is empty or unknown (values hidden)');
  }
  const products = profile.app.products.map(product => {
    const signingConfig = Object.hasOwn(local.productSigning, product.name) ? local.productSigning[product.name] : undefined;
    if (signingConfig === undefined) return { ...product };
    if (!local.signingConfigs.some(config => config.name === signingConfig)) {
      throw new Error('Local signing references a missing configuration (values hidden)');
    }
    return { ...product, signingConfig };
  });
  return { ...profile, app: { ...profile.app, signingConfigs: local.signingConfigs, products } };
};
