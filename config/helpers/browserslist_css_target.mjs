import { createRequire } from 'node:module';
import path from 'node:path';

const require = createRequire(import.meta.url);
const browserslist = require('browserslist');

const ROOT_PATH = path.resolve(import.meta.dirname, '../../');

// Browserslist ids that Vite's `build.cssTarget` names differently.
const VITE_BROWSER_NAMES = { and_chr: 'chrome', and_ff: 'firefox', ios_saf: 'ios' };
const VITE_BROWSERS = new Set(['chrome', 'edge', 'firefox', 'ios', 'safari']);

/**
 * Converts `.browserslistrc` into Vite's `build.cssTarget` format (for example `chrome123`).
 * Vite keeps the lowest version per browser. It ignores `css.lightningcss.targets`
 * when it minifies, so this is the only way to set them.
 */
export function resolveViteCssTarget() {
  return browserslist(browserslist.loadConfig({ path: ROOT_PATH })).flatMap((query) => {
    const [id, range] = query.split(' ');
    const name = VITE_BROWSER_NAMES[id] ?? id;
    return VITE_BROWSERS.has(name) ? [`${name}${range.split('-')[0]}`] : [];
  });
}
