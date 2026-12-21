#!/usr/bin/env node

/**
 * Fails when a file in vue_shared is not on the allowlist, or when an allowlist entry no longer
 * exists. The CODEOWNERS entry for the allowlist, not this script, gates new entries.
 *
 * Run from the repository root.
 *
 * Usage:
 *   node scripts/frontend/check_vue_shared_allowlist.mjs        # check
 *   node scripts/frontend/check_vue_shared_allowlist.mjs --fix  # remove entries that no longer exist
 */
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

const ALLOWLIST_PATH = 'config/vue_shared_allowlist.txt';
const VUE_SHARED_DIRS = [
  'app/assets/javascripts/vue_shared',
  'ee/app/assets/javascripts/vue_shared',
];
const DOCS_URL =
  'https://docs.gitlab.com/development/fe_guide/package_boundaries/#add-a-file-to-vue_shared';

function parseAllowlist(text) {
  return text
    .split('\n')
    .map((line) => line.trim())
    .filter((line) => line && !line.startsWith('#'));
}

// Tracked and new files, but not files git ignores, such as .DS_Store. Danger asks for a story
// next to each vue_shared component, so stories are not checked. The index also lists files
// that are deleted on disk but not staged, so those are dropped.
function listVueSharedFiles(root) {
  const output = execFileSync(
    'git',
    ['ls-files', '--cached', '--others', '--exclude-standard', '-z', '--', ...VUE_SHARED_DIRS],
    { cwd: root, encoding: 'utf8' },
  );

  return [...new Set(output.split('\0'))]
    .filter((file) => file && !file.endsWith('.stories.js'))
    .filter((file) => fs.existsSync(path.join(root, file)))
    .sort();
}

function compareWithAllowlist({ files, allowlist }) {
  const allowed = new Set(allowlist);
  const present = new Set(files);

  return {
    added: files.filter((file) => !allowed.has(file)),
    stale: allowlist.filter((entry) => !present.has(entry)),
  };
}

function formatFailure({ added, stale }) {
  const sections = [];

  if (added.length) {
    sections.push(
      [
        'These files in vue_shared are not on the allowlist:',
        ...added.map((file) => `  ${file}`),
        '',
        'Do not add new files to vue_shared. Move each file to the feature folder of the code that',
        'uses it, for example app/assets/javascripts/<feature>/components/.',
        `If the file is shared by several features, add it to ${ALLOWLIST_PATH} and ask a`,
        'code owner of the allowlist in #g-ui_platform to approve the merge request.',
        `See ${DOCS_URL}`,
      ].join('\n'),
    );
  }

  if (stale.length) {
    sections.push(
      [
        `These entries in ${ALLOWLIST_PATH} no longer exist:`,
        ...stale.map((file) => `  ${file}`),
        '',
        'Remove them. To do this, run:',
        '  node scripts/frontend/check_vue_shared_allowlist.mjs --fix',
      ].join('\n'),
    );
  }

  return sections.join('\n\n');
}

export function run({ root = process.cwd(), fix = false } = {}) {
  const allowlistFile = path.join(root, ALLOWLIST_PATH);
  const text = fs.readFileSync(allowlistFile, 'utf8');
  const result = compareWithAllowlist({
    files: listVueSharedFiles(root),
    allowlist: parseAllowlist(text),
  });

  if (fix && result.stale.length) {
    const stale = new Set(result.stale);
    const kept = text.split('\n').filter((line) => !stale.has(line.trim()));
    fs.writeFileSync(allowlistFile, kept.join('\n'));
    console.log(`Removed ${stale.size} entries from ${ALLOWLIST_PATH}.`);
    result.stale = [];
  }

  if (result.added.length || result.stale.length) {
    console.error(formatFailure(result));
    return 1;
  }

  console.log('All files in vue_shared are on the allowlist.');
  return 0;
}

if (process.argv[1]?.endsWith('check_vue_shared_allowlist.mjs')) {
  process.exitCode = run({ fix: process.argv.includes('--fix') });
}
