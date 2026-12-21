#!/usr/bin/env node

// Checks that the Yarn release committed in .yarn/releases is the published
// @yarnpkg/cli-dist build of the version in package.json's packageManager.
// The release is a minified bundle nobody can review, so this is what makes it trustworthy.

import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readFileSync, readdirSync } from 'node:fs';
import path from 'node:path';
import packageJson from '../../package.json' with { type: 'json' };

const ROOT = path.resolve(import.meta.dirname, '../..');
const RELEASES_DIR = '.yarn/releases';
const FETCH_TIMEOUT_MS = 60_000;

function fail(message) {
  console.error(`ERROR: ${message}`);
  process.exit(1);
}

function digest(buffer, encoding) {
  return createHash('sha512').update(buffer).digest(encoding);
}

function isIndented(line) {
  return /^\s/.test(line);
}

// Indented lines belong to the key above them. Blank and comment lines hold no key.
function startsKey(line) {
  return line !== '' && !isIndented(line) && !line.startsWith('#');
}

// A camelCase word followed by a colon, like Yarn's own settings. Undefined for anything else.
function plainKey(line) {
  return /^([a-zA-Z][a-zA-Z0-9]*):( |$)/.exec(line)?.[1];
}

const { packageManager } = packageJson;
const match = /^yarn@(\d+\.\d+\.\d+)\+sha512\.([0-9a-f]{128})$/.exec(packageManager ?? '');
// `yarn set version` writes packageManager without the hash.
if (!match) {
  fail(
    `package.json packageManager must be yarn@<version>+sha512.<hash>, got "${packageManager}". ` +
      'Get the hash with `sha512sum .yarn/releases/yarn-<version>.cjs`.',
  );
}
const [, version, packageManagerHash] = match;

const expectedPath = `${RELEASES_DIR}/yarn-${version}.cjs`;
// Yarn parses .yarnrc.yml as YAML. Accept only plain top-level keys, each set once, so
// quoted or duplicate keys can't make Yarn read a different yarnPath than this check.
const yarnrc = readFileSync(path.join(ROOT, '.yarnrc.yml'), 'utf8');
// YAML also breaks lines on \r, which would hide a key from the \n split below.
if (/[^\x20-\x7e\n]/.test(yarnrc)) {
  fail('.yarnrc.yml must contain only printable ASCII and \\n line endings');
}
const yarnrcLines = yarnrc.split('\n');
const yarnrcKeys = new Set();
yarnrcLines.forEach((line, index) => {
  if (!startsKey(line)) return;
  const key = plainKey(line);
  if (!key) fail(`.yarnrc.yml line ${index + 1} must start with a plain key, got "${line}"`);
  if (yarnrcKeys.has(key)) fail(`.yarnrc.yml sets ${key} more than once`);
  yarnrcKeys.add(key);
});
// Plugins run code this check doesn't verify.
if (yarnrcKeys.has('plugins')) fail('.yarnrc.yml must not set plugins');

const yarnPathIndex = yarnrcLines.indexOf(`yarnPath: ${expectedPath}`);
if (yarnPathIndex === -1) fail(`.yarnrc.yml must contain the line "yarnPath: ${expectedPath}"`);
// An indented line right after it would continue the value.
const lineAfterYarnPath = yarnrcLines.slice(yarnPathIndex + 1).find((line) => line.trim());
if (lineAfterYarnPath && isIndented(lineAfterYarnPath)) {
  fail('.yarnrc.yml yarnPath must not continue on the next line');
}

// Yarn reads the closest .yarnrc.yml, and Yarn 1 reads .yarnrc, so another one could redirect yarnPath.
const otherYarnrcs = execFileSync(
  'git',
  ['ls-files', '--', ':(glob)**/.yarnrc.yml', ':(glob)**/.yarnrc'],
  {
    cwd: ROOT,
    encoding: 'utf8',
  },
)
  .split('\n')
  .filter((file) => file && file !== '.yarnrc.yml');
if (otherYarnrcs.length) fail(`remove other Yarn config files: ${otherYarnrcs.join(', ')}`);

const releases = readdirSync(path.join(ROOT, RELEASES_DIR));
const stale = releases.filter((file) => file !== path.basename(expectedPath));
if (stale.length) fail(`remove other Yarn releases from ${RELEASES_DIR}: ${stale.join(', ')}`);

const release = readFileSync(path.join(ROOT, expectedPath));
if (digest(release, 'hex') !== packageManagerHash) {
  fail(`${expectedPath} does not match the sha512 in package.json packageManager`);
}

const metadataResponse = await fetch(`https://registry.npmjs.org/@yarnpkg/cli-dist/${version}`, {
  signal: AbortSignal.timeout(FETCH_TIMEOUT_MS),
});
if (!metadataResponse.ok)
  fail(`fetching @yarnpkg/cli-dist@${version}: HTTP ${metadataResponse.status}`);
const { dist } = await metadataResponse.json();

const tarballResponse = await fetch(dist.tarball, {
  signal: AbortSignal.timeout(FETCH_TIMEOUT_MS),
});
if (!tarballResponse.ok) fail(`fetching ${dist.tarball}: HTTP ${tarballResponse.status}`);
const tarball = Buffer.from(await tarballResponse.arrayBuffer());
if (`sha512-${digest(tarball, 'base64')}` !== dist.integrity) {
  fail(`${dist.tarball} does not match its npm integrity ${dist.integrity}`);
}

const published = execFileSync('tar', ['-xzOf', '-', 'package/bin/yarn.js'], {
  input: tarball,
  maxBuffer: 64 * 1024 * 1024,
});
if (!published.equals(release)) {
  fail(`${expectedPath} differs from package/bin/yarn.js in @yarnpkg/cli-dist@${version}`);
}

console.log(`${expectedPath} matches @yarnpkg/cli-dist@${version} (${dist.integrity})`);
