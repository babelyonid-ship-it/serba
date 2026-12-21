import path from 'node:path';
import fs from 'node:fs';
import { ESLint } from 'eslint';
import * as prettier from 'prettier';
import eslintConfig from '../../../../eslint.config.mjs';

export const ROOT_PATH = path.resolve(import.meta.dirname, '../../../../');

/**
 * Strips the repo ESLint config down to one rule, keeping its repo severity and bypassing the
 * `.eslint_todo` configs that turn it off. Pass `ignoreRepoRuleConfig` to enable it as `'error'`
 * on every linted file, dropping the repo's file scoping and rule options.
 */
export function getOverrideConfig(rule, { ignoreRepoRuleConfig = false } = {}) {
  return eslintConfig.map((config) => {
    // Keep global-ignore objects untouched: adding any other key would turn
    // them into scoped configs and drop the global ignores.
    if (config.ignores && !config.files && !config.rules) {
      return config;
    }
    // With every other rule stripped, the fix pass would remove every eslint-disable as unused.
    const linterOptions = { ...config.linterOptions, reportUnusedDisableDirectives: 'off' };
    if (ignoreRepoRuleConfig) {
      return { ...config, linterOptions, rules: { [rule]: 'error' } };
    }
    const ruleSeverity = config.rules?.[rule];
    if (ruleSeverity && ruleSeverity !== 'off') {
      return { ...config, linterOptions, rules: { [rule]: ruleSeverity } };
    }
    return { ...config, linterOptions, rules: {} };
  });
}

export async function writeFormatted(filePath, source) {
  const prettierConfig = await prettier.resolveConfig(filePath);
  const formatted = await prettier.format(source, { ...prettierConfig, filepath: filePath });
  fs.writeFileSync(filePath, formatted);
}

/**
 * Runs the full repo config with `--fix` over the touched files, then formats them. This fixes
 * the import order of inserted imports and removes eslint-disable directives the fix made unused.
 */
export async function fixWithRepoConfig(filePaths) {
  console.log(`Running the repo ESLint config with --fix over ${filePaths.length} file(s)...`);
  const results = await new ESLint({ fix: true, cache: false }).lintFiles(filePaths);
  await ESLint.outputFixes(results);
  await Promise.all(
    filePaths.map((filePath) => writeFormatted(filePath, fs.readFileSync(filePath, 'utf8'))),
  );
}

const formatSite = (filePath, message) =>
  `${path.relative(ROOT_PATH, filePath)}:${message.line}:${message.column}`;

/**
 * Splits the rule's messages into fixable and residual sites. In fix mode, `messages` only
 * contains what could not be fixed. In list mode, fixable messages carry a `fix` property.
 */
export function collectSites(results, rule, list) {
  const fixable = [];
  const residual = [];
  results.forEach((result) => {
    result.messages.forEach((message) => {
      if (message.ruleId !== rule) return;
      (list && message.fix ? fixable : residual).push(formatSite(result.filePath, message));
    });
  });
  return { fixable, residual };
}

export function printFixable(fixable) {
  if (fixable.length > 0) {
    console.log(`\n${fixable.length} fixable site(s):`);
    fixable.forEach((site) => console.log(`  ${site}`));
  }
}

export function printResidual(residual) {
  if (residual.length > 0) {
    console.log(`\n${residual.length} residual site(s) this codemod will NOT touch:`);
    residual.forEach((site) => console.log(`  ${site}`));
  } else {
    console.log('\nNo residual sites.');
  }
}
