const { IS_PRODUCTION, RSPACK_OUTPUT_PATH, RSPACK_PUBLIC_PATH } = require('../rspack.constants');

function buildOutput({ hashed = IS_PRODUCTION } = {}) {
  return {
    path: RSPACK_OUTPUT_PATH,
    publicPath: RSPACK_PUBLIC_PATH,
    filename: hashed ? '[name].[contenthash:8].bundle.js' : '[name].bundle.js',
    chunkFilename: hashed ? '[name].[contenthash:8].chunk.js' : '[name].chunk.js',
    globalObject: 'this',
  };
}

module.exports = { buildOutput };
