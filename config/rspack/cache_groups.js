const { SANDBOX_LAYER } = require('../helpers/entry_points');
const { autoEntriesCount } = require('./entries');

const universal = Math.ceil(autoEntriesCount * 0.9);

// Rspack calls a cache group `test` as `test(module, { chunkGraph, moduleGraph })`.
const moduleChunks = (module, chunkGraph) => Array.from(chunkGraph.getModuleChunksIterable(module));

// `layouts/_head.html.haml` loads these on every page. `duo_panel` is left out:
// anonymous users never load it.
const ALWAYS_LOADED = new Set(['main', 'super_sidebar']);

const inAlwaysLoadedEntry = (module, chunkGraph) =>
  moduleChunks(module, chunkGraph).some((chunk) => ALWAYS_LOADED.has(chunk.name));

// Like `minChunks: universal`, but usable inside a `test`, so one group can combine both rules.
const onAlmostEveryPage = (module, chunkGraph) =>
  moduleChunks(module, chunkGraph).length >= universal;

// Vendor modules of always-loaded entries join the vendor chunks, which change less often
// than app code.
const mainVendor =
  (pattern) =>
  (module, { chunkGraph }) =>
    pattern.test(module.nameForCondition() ?? '') && inAlwaysLoadedEntry(module, chunkGraph);

const notSandboxed = (layer) => layer !== SANDBOX_LAYER;

const GITLAB_UI = /[\\/]node_modules[\\/]@gitlab[\\/]ui[\\/]/;
const NODE_MODULES = /[\\/]node_modules[\\/]/;

const cacheGroups = {
  default: false,
  // One copy of the Vue 3 runtime for `main.vue3`, Vue 3 pages and the lazy chunks
  // that the super sidebar loads on every page.
  vue3_runtime: {
    priority: 30,
    name: 'vue3_runtime',
    chunks: 'all',
    layer: notSandboxed,
    enforce: true,
    test: /[\\/]node_modules[\\/]@vue[\\/]compat[\\/]/,
  },
  gitlab_ui: {
    priority: 26,
    name: 'gitlab_ui',
    chunks: 'all',
    layer: notSandboxed,
    test: GITLAB_UI,
    minChunks: universal,
  },
  framework: {
    priority: 25,
    name: 'framework',
    chunks: 'all',
    layer: notSandboxed,
    test: NODE_MODULES,
    minChunks: universal,
  },
  gitlab_ui_main: {
    priority: 24,
    name: 'gitlab_ui',
    chunks: 'all',
    layer: notSandboxed,
    enforce: true,
    test: mainVendor(GITLAB_UI),
  },
  framework_main: {
    priority: 23,
    name: 'framework',
    chunks: 'all',
    layer: notSandboxed,
    enforce: true,
    test: mainVendor(NODE_MODULES),
  },
  // Modules of always-loaded entries and the modules that almost every page uses
  // go into one chunk. `chunks: 'all'` also keeps lazy chunks from
  // copying them, and `enforce` stops the limits below from splitting it.
  main: {
    priority: 21,
    name: 'main_shared',
    chunks: 'all',
    layer: notSandboxed,
    enforce: true,
    test: (module, { chunkGraph }) =>
      inAlwaysLoadedEntry(module, chunkGraph) || onAlmostEveryPage(module, chunkGraph),
  },
  prosemirror: {
    priority: 17,
    name: 'prosemirror',
    chunks: 'all',
    layer: notSandboxed,
    test: /[\\/]node_modules[\\/]prosemirror.*?[\\/]/,
    minChunks: 2,
    reuseExistingChunk: true,
  },
  monaco: {
    priority: 15,
    name: 'monaco',
    chunks: 'all',
    layer: notSandboxed,
    test: /[\\/]node_modules[\\/]monaco-editor[\\/]/,
    minChunks: 2,
    reuseExistingChunk: true,
  },
  echarts: {
    priority: 14,
    name: 'echarts',
    chunks: 'all',
    layer: notSandboxed,
    test: /[\\/]node_modules[\\/](echarts|zrender)[\\/]/,
    minChunks: 2,
    reuseExistingChunk: true,
  },
  vendors: {
    priority: 10,
    chunks: 'async',
    test: /[\\/](node_modules|vendor[\\/]assets[\\/]javascripts)[\\/]/,
  },
  commons_initial: {
    chunks: 'initial',
    minChunks: 2,
    // Compared with module sizes before minification. Shared code below this is
    // repeated in each page instead of costing an extra request.
    minSize: 1000000,
    reuseExistingChunk: true,
  },
  commons: {
    chunks: 'async',
    minChunks: 2,
    reuseExistingChunk: true,
  },
};

module.exports = { cacheGroups };
