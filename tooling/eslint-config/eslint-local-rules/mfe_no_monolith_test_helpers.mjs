// Keeps MSW integration suites portable to an MFE package: no imports from the
// monolith spec tree. The suite's `test_support/harness.js` is the single place
// allowed to bridge to it.
import path from 'node:path';

const ALIAS_PREFIXES = ['helpers/', 'jest/', 'ee_jest/', 'ee_else_ce_jest/', 'jh_jest/'];
const EXACT_SPECIFIERS = new Set(['spec/test_constants']);
const JEST_MODULE_METHODS = new Set([
  'mock',
  'doMock',
  'requireActual',
  'requireMock',
  'createMockFromModule',
]);

export const MESSAGES = {
  noMonolithTestHelper:
    '`{{ source }}` is a monolith-only test helper. Import fixture and request helpers from ' +
    '`@gitlab/frontend-tests/integration`, `screen` and `within` from `@testing-library/vue`, ' +
    "DOM waiters from the suite's `test_support/dom_helpers.js`, and anything else from " +
    "the suite's `test_support/harness.js`.",
};

const toPosix = (filePath) => filePath.split(path.sep).join('/');

const isAlias = (source) =>
  EXACT_SPECIFIERS.has(source) || ALIAS_PREFIXES.some((prefix) => source.startsWith(prefix));

// Returns the absolute suite root and repo root for the linted file, or null
// when the file is in none of the configured suites.
const findSuite = (filename, suiteRoots) => {
  const file = toPosix(filename);

  for (const root of suiteRoots) {
    const normalizedRoot = root.replace(/\/+$/, '');
    const index = file.indexOf(`/${normalizedRoot}/`);
    if (index !== -1) {
      const repoRoot = file.slice(0, index);
      return { repoRoot, suiteRoot: `${repoRoot}/${normalizedRoot}` };
    }
  }

  return null;
};

const isRelativeIntoOtherSpecTree = (source, filename, suite) => {
  if (!suite || !(source.startsWith('./') || source.startsWith('../'))) return false;

  const resolved = path.posix.resolve(path.posix.dirname(toPosix(filename)), source);
  if (resolved.startsWith(`${suite.suiteRoot}/`)) return false;

  return path.posix.relative(suite.repoRoot, resolved).split('/').includes('spec');
};

const getStaticString = (node) => {
  if (node?.type === 'Literal' && typeof node.value === 'string') return node.value;
  if (node?.type === 'TemplateLiteral' && node.expressions.length === 0) {
    return node.quasis[0].value.cooked;
  }
  return null;
};

const isJestModuleCall = (callee) =>
  callee.type === 'MemberExpression' &&
  !callee.computed &&
  callee.object.type === 'Identifier' &&
  callee.object.name === 'jest' &&
  JEST_MODULE_METHODS.has(callee.property.name);

const isRequireCall = (callee) => callee.type === 'Identifier' && callee.name === 'require';

export const mfeNoMonolithTestHelpers = {
  meta: {
    type: 'problem',
    docs: {
      description:
        'Disallow monolith-only test helper imports in integration suites that must stay portable to an MFE package',
    },
    messages: MESSAGES,
    schema: [
      {
        type: 'object',
        properties: {
          suiteRoots: { type: 'array', items: { type: 'string' } },
        },
        required: ['suiteRoots'],
        additionalProperties: false,
      },
    ],
  },
  create(context) {
    const { suiteRoots = [] } = context.options[0] ?? {};
    const { filename } = context;
    const suite = findSuite(filename, suiteRoots);

    const check = (sourceNode) => {
      const source = getStaticString(sourceNode);
      if (source === null) return;

      if (isAlias(source) || isRelativeIntoOtherSpecTree(source, filename, suite)) {
        context.report({ node: sourceNode, messageId: 'noMonolithTestHelper', data: { source } });
      }
    };

    return {
      ImportDeclaration: (node) => check(node.source),
      ExportNamedDeclaration: (node) => check(node.source),
      ExportAllDeclaration: (node) => check(node.source),
      ImportExpression: (node) => check(node.source),
      CallExpression(node) {
        if (isRequireCall(node.callee) || isJestModuleCall(node.callee)) {
          check(node.arguments[0]);
        }
      },
    };
  },
};
