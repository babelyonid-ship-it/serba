# Yarn, classic and Berry: the offline caches and the classic offline mirror. They report npm packages.

# Yarn (npm packages). Classic keeps npm-<name>-<version>-<sha1>-integrity directories; Berry keeps
# <name>-npm-<version>-<hash>.zip files. Both write a scope's slash as a dash, which makes a scoped name
# ambiguous: classic holds the real name in node_modules/<name> inside the directory, and a Berry zip stores
# it in plain text as node_modules/@scope/name/, so that is read. Yarn 1 turns each run of characters outside
# [@a-z0-9] in the name into a dash and trims dashes at both ends, so that slug is removed from the folder name
# and the rest is the version. A Berry file ends in one or two hashes,
# <name>-npm-<version>-<locatorHash>[-<checksum>].zip, and they are dropped. The offline mirror
# (`yarn-offline-mirror`) keeps <name>-<version>.tgz files, where a scoped name is inside a gzip file and is skipped.
# A classic entry without an integrity hash, such as a git dependency, is a plain npm-<name>-<version>-<uid>
# directory that holds the whole package under node_modules/, so the zip and tgz scans skip node_modules.
_dfw_c_yarn() {
  find "$1" -type d -path '*/npm-*-integrity/node_modules/*' ! -path '*/node_modules/@*' -prune -print 2>/dev/null | awk '
    { i = index($0, "-integrity/node_modules/") + 10; n = split(substr($0, 1, i - 1), a, "/"); d = a[n]
      sub(/^npm-/, "", d); sub(/-[0-9a-f]+-integrity$/, "", d)
      name = substr($0, i + 14); slug = name; gsub(/[^@a-z0-9]+/, "-", slug); gsub(/^-+|-+$/, "", slug)
      if (name !~ /^\./ && index(d, slug "-") == 1) print "npm " name " " substr(d, length(slug) + 2) }'
  find "$1" -type d -path '*/npm-@*-integrity/node_modules/@*/*' -prune -print 2>/dev/null | awk '
    { i = index($0, "-integrity/node_modules/") + 10; n = split(substr($0, 1, i - 1), a, "/"); d = a[n]
      sub(/^npm-/, "", d); sub(/-[0-9a-f]+-integrity$/, "", d)
      name = substr($0, i + 14); slug = name; gsub(/[^@a-z0-9]+/, "-", slug); gsub(/^-+|-+$/, "", slug)
      if (index(d, slug "-") == 1) print "npm " name " " substr(d, length(slug) + 2) }'
  find "$1" -type d \( -name 'npm-*-integrity' -o -name node_modules \) -prune -o -type f -name '*-npm-*.zip' -print 2>/dev/null | awk -v h10="[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]" '
    { n = split($0, a, "/"); f = a[n]; sub(/\.zip$/, "", f)
      last = 0
      for (i = length(f) - 5; i >= 1; i--) if (substr(f, i, 5) == "-npm-" && substr(f, i + 5, 1) ~ /[0-9]/) { last = i; break }
      if (!last) next
      name = substr(f, 1, last - 1); v = substr(f, last + 5)
      if (!sub("-" h10 "-[0-9a-z][0-9a-z]*$", "", v)) sub("-" h10 "$", "", v)
      if (substr(name, 1, 1) == "@") next
      if (name != "" && v != "") print "npm " name " " v }'
  # One find lists the scoped zips and one grep reads the first node_modules/@scope/name/ of all of them,
  # so a large cache does not start a process for each zip. The name is limited to the characters of a
  # package name, so the bytes of a zip header between two entries cannot be taken for a part of it.
  {
    find "$1" -type d \( -name 'npm-*-integrity' -o -name node_modules \) -prune -o -type f -name '@*-npm-*.zip' -print 2>/dev/null | sed 's|^|F:|'
    LC_ALL=C find "$1" -type d \( -name 'npm-*-integrity' -o -name node_modules \) -prune -o -type f -name '@*-npm-*.zip' -exec grep -a -o -m 1 -H 'node_modules/@[A-Za-z0-9._~-]*/[A-Za-z0-9._~-]*/' {} + 2>/dev/null | sed 's|^|M:|' || true
  } | awk -v h10="[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]" '
    /^F:/ { files[++nf] = substr($0, 3); next }
    /^M:/ { s = substr($0, 3); if (!match(s, /:node_modules\/@[^\/]*\/[^\/]*\/$/)) next
            f = substr(s, 1, RSTART - 1)
            if (!(f in found)) found[f] = substr(s, RSTART + 14, RLENGTH - 15) }
    END { for (k = 1; k <= nf; k++) {
            f = files[k]; n = split(f, a, "/"); b = a[n]; sub(/\.zip$/, "", b)
            name = (f in found) ? found[f] : ""; dashed = name; gsub("/", "-", dashed)
            if (name == "" || index(b, dashed "-npm-") != 1 || substr(b, length(dashed) + 6, 1) !~ /[0-9]/) {
              print "skipped-scoped-berry-package " b; continue }
            v = substr(b, length(dashed) + 6)
            if (!sub("-" h10 "-[0-9a-z][0-9a-z]*$", "", v)) sub("-" h10 "$", "", v)
            print "npm " name " " v } }'
  find "$1" -type d \( -name 'npm-*-integrity' -o -name node_modules \) -prune -o -type f -name '*.tgz' -print 2>/dev/null | awk '
    { n = split($0, a, "/"); f = a[n]; sub(/\.tgz$/, "", f)
      if (substr(f, 1, 1) == "@") { print "skipped-scoped-mirror-package " f; next }
      if (!match(f, /-[0-9]+\.[0-9]+\.[0-9]+/)) next
      print "npm " substr(f, 1, RSTART - 1) " " substr(f, RSTART + 1) }'
  return 0
}

_dfw_c_yarn_roots() {
  {
    echo "${YARN_CACHE_FOLDER:-}"
    for _dfw_c_d in .yarn-cache .yarn/cache; do echo "${CI_PROJECT_DIR:-.}/$_dfw_c_d"; done
  } | sed 's|/*$||' | sort -u
}

_dfw_c_detect_yarn() { _dfw_c_emit yarn "$(_dfw_c_yarn_roots)"; }

_dfw_c_readers="${_dfw_c_readers:-} yarn"
