// Sandboxed iframes have an opaque origin, so they never reuse the page's cached chunks.
// Their own layer gives them separate copies of every module, kept out of shared chunks.
const SANDBOX_LAYER = 'sandbox';

const baseEntryPoints = {
  main: './entrypoints/main.js',
  sentry: './sentry/index.js',
  coverage_persistence: './entrypoints/coverage_persistence.js',
  test_utils: './entrypoints/test_utils.js',
  performance_bar: './entrypoints/performance_bar.js',
  jira_connect_app: './entrypoints/jira_connect_app.js',
  sandboxed_mermaid_v12: { import: './lib/mermaid_v12.js', layer: SANDBOX_LAYER },
  redirect_listbox: './entrypoints/behaviors/redirect_listbox.js',
  sandboxed_swagger: { import: './lib/swagger.js', layer: SANDBOX_LAYER },
  super_sidebar: './entrypoints/super_sidebar.js',
  tracker: './entrypoints/tracker.js',
  graphql_explorer: './entrypoints/graphql_explorer.js',
  duo_panel: './entrypoints/duo_panel.js',
};

/**
 * Entry name of a page entry, from its `index.js` path relative to a JS root:
 * `pages/projects/jobs/show/index.js` -> `pages.projects.jobs.show`.
 */
const pageEntryName = (indexPath) => indexPath.replace(/\/index\.js$/, '').replace(/\//g, '.');

module.exports = { baseEntryPoints, pageEntryName, SANDBOX_LAYER };
