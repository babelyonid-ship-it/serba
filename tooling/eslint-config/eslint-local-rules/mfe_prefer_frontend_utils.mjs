import { readdirSync, readFileSync } from 'node:fs';
import path from 'node:path';
import vueEslintParser from 'vue-eslint-parser';

export const FRONTEND_UTILS_SOURCE = '@gitlab/frontend-utils';

export const MESSAGES = {
  preferFrontendUtils: 'Import `{{ name }}` from `{{ source }}`.',
};

// The version the exclusions and KEPT_LOCAL_NAMES_BY_MODULE below were checked against.
// Re-check them before bumping it.
export const AUDITED_PACKAGE_VERSION = '0.6.2';

const MONOLITH_UTILS_DIR = path.resolve(
  import.meta.dirname,
  '../../../app/assets/javascripts/lib/utils',
);

const exportedName = (node) => (node.type === 'Identifier' ? node.name : node.value);

export const packageNamesIn = (code) => {
  const { ast } = vueEslintParser.parseForESLint(code, {
    ecmaVersion: 'latest',
    sourceType: 'module',
  });

  return ast.body
    .filter(
      (node) =>
        node.type === 'ExportNamedDeclaration' && node.source?.value === FRONTEND_UTILS_SOURCE,
    )
    .flatMap((node) =>
      node.specifiers.map((specifier) => [
        exportedName(specifier.exported),
        exportedName(specifier.local),
      ]),
    );
};

/**
 * Monolith utility modules mapped to the names they re-export from
 * `@gitlab/frontend-utils`, each to the package's own name for it. Names the
 * monolith keeps as local code are left out, see `EXCLUDED_NAMES_BY_MODULE`
 * and `KEPT_LOCAL_NAMES_BY_MODULE`.
 */
export const PACKAGE_NAMES_BY_MODULE = Object.fromEntries(
  readdirSync(MONOLITH_UTILS_DIR)
    .filter((file) => file.endsWith('.js'))
    .map((file) => [file, readFileSync(path.join(MONOLITH_UTILS_DIR, file), 'utf8')])
    .filter(([, code]) => code.includes(FRONTEND_UTILS_SOURCE))
    .map(([file, code]) => [
      `~/lib/utils/${file.replace(/\.js$/, '')}`,
      new Map(packageNamesIn(code)),
    ])
    .filter(([, names]) => names.size > 0),
);

const URL_FALLBACK =
  'does not fall back to `window.location` or `gon.relative_url_root` without explicit arguments';

// Names both export whose package version behaves differently, with the difference.
// Keep them as local code; the spec fails if a module re-exports one.
export const EXCLUDED_NAMES_BY_MODULE = {
  '~/lib/utils/number_utils': {
    countFloatingPointDigits: 'returns 4 instead of 0 for integers',
    numberToHumanSize: 'does not translate units unless the caller passes `gettext`',
    numberToHumanSizeSplit: 'does not translate units unless the caller passes `gettext`',
    numberToMetricPrefix: 'returns `1000k` instead of `1m` near a million',
  },
  '~/lib/utils/text_utility': {
    truncateByWords: 'adds an ellipsis to short text that contains repeated whitespace',
  },
  '~/lib/utils/url_utility': {
    appendLineRangeHashToUrl: URL_FALLBACK,
    constructWebIDEPath: URL_FALLBACK,
    getHTTPProtocol: URL_FALLBACK,
    getLineRangeFromHash: URL_FALLBACK,
    getParameterByName: URL_FALLBACK,
    getParameterValues: URL_FALLBACK,
    isReasonableGitUrl: 'throws instead of returning `false` for URLs like `http://256.1.1.1`',
    parseUrlPathname: URL_FALLBACK,
    refreshCurrentPage:
      'treats its first argument as the window, so passing it as an event handler throws',
    removeParams: URL_FALLBACK,
    setUrlParams: URL_FALLBACK,
    stripRelativeUrlRootFromPath: URL_FALLBACK,
    webIDEUrl: URL_FALLBACK,
  },
};

const SPIED_ON =
  'specs spy on it, and a re-exported binding cannot be redefined; re-exporting it is planned in https://gitlab.com/gitlab-org/gitlab/-/work_items/646061';
const COOKIES_MOCKED =
  'specs mock `~/lib/utils/cookies`, which the package bypasses; re-exporting it is planned in https://gitlab.com/gitlab-org/gitlab/-/work_items/646061';
const SPIED_ON_AND_COOKIES_MOCKED =
  'specs spy on it and mock `~/lib/utils/cookies`, which the package bypasses; re-exporting it is planned in https://gitlab.com/gitlab-org/gitlab/-/work_items/646061';
const ACCESSOR_UTILITIES_MOCKED =
  'specs mock `AccessorUtilities`, which the package bypasses; re-exporting it is planned in https://gitlab.com/gitlab-org/gitlab/-/work_items/646061';

// Names the package exports with the same behaviour that the monolith still keeps as local code,
// with the reason. This list should shrink to empty as they are re-exported.
export const KEPT_LOCAL_NAMES_BY_MODULE = {
  '~/lib/utils/common_utils': {
    getCookie: COOKIES_MOCKED,
    setCookie: SPIED_ON_AND_COOKIES_MOCKED,
  },
  '~/lib/utils/local_storage': {
    getSessionStorageValue: ACCESSOR_UTILITIES_MOCKED,
    getStorageValue: ACCESSOR_UTILITIES_MOCKED,
    removeSessionStorageValue: ACCESSOR_UTILITIES_MOCKED,
    removeStorageValue: ACCESSOR_UTILITIES_MOCKED,
    saveSessionStorageValue: ACCESSOR_UTILITIES_MOCKED,
    saveStorageValue: ACCESSOR_UTILITIES_MOCKED,
  },
  '~/lib/utils/url_utility': {
    getBaseURL: SPIED_ON,
    getLocationHash: SPIED_ON,
    isValidURL: SPIED_ON,
    mergeUrlParams: SPIED_ON,
    relativePathToAbsolute: SPIED_ON,
    updateHistory: SPIED_ON,
    visitUrl: SPIED_ON,
  },
};

// Package modules with no `~/lib/utils` counterpart to cover, with the reason.
export const EXCLUDED_MODULES = {
  locale:
    '`~/locale` and the package each build their own Jed instance and delete `window.translations`, so mixing them drops translations',
};

const packageNamesFor = (source) =>
  PACKAGE_NAMES_BY_MODULE[source.replace(/\.js$/, '')] ?? new Map();

export const mfePreferFrontendUtils = {
  meta: {
    type: 'suggestion',
    docs: {
      description: 'require utilities that @gitlab/frontend-utils exports to be imported from it',
    },
    messages: MESSAGES,
    schema: [],
  },
  create(context) {
    const reportCovered = (source, names) => {
      const covered = packageNamesFor(source);

      names.forEach(({ node, name }) => {
        if (covered.has(name)) {
          context.report({
            node,
            messageId: 'preferFrontendUtils',
            data: { name: covered.get(name), source: FRONTEND_UTILS_SOURCE },
          });
        }
      });
    };

    return {
      ImportDeclaration(node) {
        reportCovered(
          node.source.value,
          node.specifiers
            .filter((specifier) => specifier.type === 'ImportSpecifier')
            .map((specifier) => ({ node: specifier, name: exportedName(specifier.imported) })),
        );
      },
      ExportNamedDeclaration(node) {
        if (!node.source) return;

        reportCovered(
          node.source.value,
          node.specifiers.map((specifier) => ({
            node: specifier,
            name: exportedName(specifier.local),
          })),
        );
      },
    };
  },
};
