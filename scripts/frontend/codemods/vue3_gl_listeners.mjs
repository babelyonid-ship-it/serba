#!/usr/bin/env node

/**
 * Codemod: rewrite template `$listeners` usage in .vue files to the
 * dual-runtime `glListeners()` method.
 *
 *   v-on="$listeners"                   -> v-on="glListeners()"
 *   v-on="{ ...$listeners, input: fn }" -> v-on="{ ...glListeners(), input: fn }"
 *
 * `glListeners()` (app/assets/javascripts/lib/utils/vue3compat/gl_listeners_mixin.js)
 * returns `$listeners` on Vue 2 and under @vue/compat — production behavior
 * is unchanged — and the map derived from the `$attrs` `onX` keys on plain
 * Vue 3, where `$listeners` no longer exists.
 *
 * The first fixed site per file also injects the `glListenersMixin` import and
 * registers it in the component's `mixins` array. Script reads of
 * `this.$listeners` are reported as residual sites and never fixed: listener
 * keys are spelled differently per runtime, so named lookups must go through
 * `glListener(name)` and iteration shapes need a per-site decision.
 *
 * Detection and the fix itself are owned by the `local-rules/vue3-gl-listeners`
 * ESLint rule (tooling/eslint-config/eslint-local-rules/vue3_gl_listeners.mjs);
 * this script drives that rule's autofix in batch, then runs the full repo
 * ESLint config with `--fix` over the touched files (import ordering) and
 * formats them with Prettier. Files whose default export the rule cannot
 * extend mechanically, and usages outside the default export, are left
 * untouched and printed as residual sites.
 *
 * Usage:
 *   # Dry run: list fixable and residual sites without touching files
 *   node scripts/frontend/codemods/vue3_gl_listeners.mjs --list [paths...]
 *
 *   # Apply fixes (defaults to app/assets/javascripts and
 *   # ee/app/assets/javascripts; pass directories or globs to run a wave)
 *   node scripts/frontend/codemods/vue3_gl_listeners.mjs [paths...]
 */

import fs from 'node:fs';
import { ESLint } from 'eslint';
import { program } from 'commander';
import {
  collectSites,
  fixWithRepoConfig,
  getOverrideConfig,
  printFixable,
  printResidual,
} from './lib/eslint_codemod.mjs';

const RULE = 'local-rules/vue3-gl-listeners';
const DEFAULT_PATHS = ['./app/assets/javascripts/**/*.vue', './ee/app/assets/javascripts/**/*.vue'];

async function main() {
  program
    .description('Rewrites $listeners usage to the dual-runtime glListeners() mixin method.')
    .option('--list', 'Dry run: print fixable and residual sites without modifying files.')
    .argument('[paths...]', 'Files, directories or globs to transform.')
    .parse(process.argv);

  const options = program.opts();
  const lintPaths = program.args.length > 0 ? program.args : DEFAULT_PATHS;

  const eslint = new ESLint({
    overrideConfigFile: true,
    overrideConfig: getOverrideConfig(RULE, { ignoreRepoRuleConfig: true }),
    fix: !options.list,
    cache: false,
  });

  console.log(`Linting ${lintPaths.join(', ')} with ${RULE}...`);
  const results = await eslint.lintFiles(lintPaths);

  const touchedFiles = [];
  results.forEach((result) => {
    if (result.output !== undefined) {
      touchedFiles.push(result.filePath);
      fs.writeFileSync(result.filePath, result.output);
    }
  });
  const { fixable, residual } = collectSites(results, RULE, options.list);

  if (options.list) {
    printFixable(fixable);
  } else if (touchedFiles.length > 0) {
    await fixWithRepoConfig(touchedFiles);
    console.log(`\nFixed and formatted ${touchedFiles.length} file(s).`);
  } else {
    console.log('\nNo fixable sites found.');
  }
  printResidual(residual);
}

main();
