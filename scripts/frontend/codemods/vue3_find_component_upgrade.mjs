#!/usr/bin/env node

/**
 * Codemod: migrate jest specs off the VTU v1 "find upgrade".
 *
 * Rewrites string-selector finder calls whose result flows into
 * component-only wrapper APIs (`.vm`, `.props()`, `.setProps()`,
 * `.setData()`, `.emitted()`, `.destroy()`, `.unmount()`):
 *
 *   find -> findComponent
 *   findAll -> findAllComponents
 *   findByTestId -> findComponentByTestId
 *   findAllByTestId -> findAllComponentsByTestId
 *
 * Detection and the fix itself are owned by the
 * `local-rules/vue3-find-component-upgrade` ESLint rule
 * (tooling/eslint-config/eslint-local-rules/vue3_find_component_upgrade.mjs);
 * this script drives that rule's autofix in batch and formats touched files
 * with Prettier. Sites the rule reports without a fix (e.g. finders mixing
 * component-only APIs with setValue/setChecked/setSelected) are left
 * untouched and printed as residual sites for manual follow-up.
 *
 * Usage:
 *   # Dry run: list fixable and residual sites without touching files
 *   node scripts/frontend/codemods/vue3_find_component_upgrade.mjs --list [paths...]
 *
 *   # Apply fixes (defaults to spec/frontend and ee/spec/frontend)
 *   node scripts/frontend/codemods/vue3_find_component_upgrade.mjs [paths...]
 *
 * After applying to previously-exempted files, regenerate the todo list:
 *   node scripts/frontend/generate_eslint_todo_list.mjs local-rules/vue3-find-component-upgrade
 */

import { ESLint } from 'eslint';
import { program } from 'commander';
import {
  collectSites,
  getOverrideConfig,
  printFixable,
  printResidual,
  writeFormatted,
} from './lib/eslint_codemod.mjs';

const RULE = 'local-rules/vue3-find-component-upgrade';
const DEFAULT_PATHS = ['./spec/frontend/**/*.js', './ee/spec/frontend/**/*.js'];

async function main() {
  program
    .description('Rewrites string-selector find() calls used with component-only wrapper APIs.')
    .option('--list', 'Dry run: print fixable and residual sites without modifying files.')
    .argument('[paths...]', 'Files, directories or globs to transform.')
    .parse(process.argv);

  const options = program.opts();
  const lintPaths = program.args.length > 0 ? program.args : DEFAULT_PATHS;

  const eslint = new ESLint({
    overrideConfigFile: true,
    overrideConfig: getOverrideConfig(RULE),
    fix: !options.list,
    cache: false,
  });

  console.log(`Linting ${lintPaths.join(', ')} with ${RULE}...`);
  const results = await eslint.lintFiles(lintPaths);

  const fixed = results.filter((result) => result.output !== undefined);
  await Promise.all(fixed.map((result) => writeFormatted(result.filePath, result.output)));
  const { fixable, residual } = collectSites(results, RULE, options.list);

  if (options.list) {
    printFixable(fixable);
  } else {
    console.log(`\nFixed and formatted ${fixed.length} file(s).`);
  }
  printResidual(residual);
}

main();
