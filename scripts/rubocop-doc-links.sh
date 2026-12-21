#!/usr/bin/env bash
#
# Runs the doc-links cops without reusing the RuboCop result cache.
#
# Why: these cops check links against doc/**/*.md. The cache key does not include the docs
# (hashing them reset the cache on most master pipelines), so a cached result for an unchanged
# Ruby file can be stale after a doc change. This script is the check that catches it.
#
# Why only some files: the cops only report on `help_page_path`, `help_page_url` and
# `docs.gitlab.com` URLs, so the other Ruby files can be skipped, which keeps an uncached
# run short. spec/rubocop/docs_anchor_helpers_spec.rb fails if FILE_PATTERN or COPS stop
# matching what the cops look for.

set -euo pipefail

# git grep only searches the current directory, so always search the whole repository.
repo_root="$(git rev-parse --show-toplevel)"
cd "${repo_root}"

FILE_PATTERN='help_page_(path|url)|docs\.gitlab\.com'
COPS='Gitlab/DocumentationLinks/Link,Gitlab/DocumentationLinks/HardcodedUrl'

# git grep exits 1 when nothing matches, which the empty check below reports. Other errors fail the script.
matches=$(git grep --untracked -lE "${FILE_PATTERN}" -- '*.rb' '*.rake' ':(exclude)vendor/') || [ "$?" -eq 1 ]

if [ -z "${matches}" ]; then
  echo "No Ruby file matches '${FILE_PATTERN}', so the doc-links cops would check nothing. Update FILE_PATTERN."
  exit 1
fi

# An array (not mapfile, which macOS bash 3.2 lacks) keeps file names from being split or globbed.
files=()
while IFS= read -r file; do
  files+=("${file}")
done <<< "${matches}"

# Uncached run on all cores:
# - An empty cache root cannot hold stale results and keeps --parallel working (--cache false turns it off).
# - RUBOCOP_CACHE_ROOT wins over --cache-root and CacheRootDirectory, so an exported value cannot bring a cache back.
# - mktemp runs in its own assignment so `set -e` stops the script if it fails, before the trap exists.
# - pwd -P resolves symlinks like macOS /var, which RuboCop warns about once per file.
# - --force-exclusion keeps the .rubocop.yml excludes in effect for files passed by name.
tmp_dir="$(mktemp -d)"
trap 'rm -rf "${tmp_dir}"' EXIT
cache_root="$(cd "${tmp_dir}" && pwd -P)"
RUBOCOP_CACHE_ROOT="${cache_root}" bundle exec rubocop --only "${COPS}" --parallel --force-exclusion -- "${files[@]}"
