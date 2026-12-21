# pnpm: the virtual store of node_modules and the content-addressable store. They report npm packages.

# pnpm (npm packages). $1 is a directory. A node_modules/.pnpm directory holds one directory per package,
# <name>@<version> with a scope's slash written as `+`, and a `_<peers>` suffix. The store of pnpm 10 keeps
# one index file per package in index/<xx>/<hash>-<name>@<version>.json, with the same `+` for a slash.
# `pnpm dlx` (pnpx) installs into a node_modules/.pnpm of its own, in pnpm's cache directory.
# The store of pnpm 8 and 9 keeps v3/files/<xx>/<hash>-index.json, whose JSON starts {"name":...,"version":...}.
_dfw_c_pnpm() {
  find "$1" -type d -path '*/node_modules/.pnpm/*' -prune -print 2>/dev/null | awk '
    { n = split($0, a, "/"); d = a[n]; if (a[n - 1] != ".pnpm") next
      i = index(substr(d, 2), "@"); if (i == 0) next
      name = substr(d, 1, i); v = substr(d, i + 2); sub(/_.*/, "", v)
      if (v !~ /^[0-9]+\.[0-9]+\.[0-9]+/) next
      sub(/\+/, "/", name); print "npm " name " " v }'
  find "$1" -type f -path '*/index/*' -name '*.json' 2>/dev/null | awk '
    { n = split($0, a, "/"); f = a[n]; sub(/\.json$/, "", f)
      if (a[n - 2] != "index") next
      i = index(f, "-"); if (i == 0) next
      f = substr(f, i + 1); j = index(substr(f, 2), "@"); if (j == 0) next
      name = substr(f, 1, j); v = substr(f, j + 2)
      if (v !~ /^[0-9]+\.[0-9]+\.[0-9]+/) next
      sub(/\+/, "/", name); print "npm " name " " v }'
  find "$1" -type d -name node_modules -prune -o -type f -name '*-index.json' -exec awk '
    FNR == 1 && match($0, /^\{"name":"[^"]*","version":"[^"]*"/) {
      s = substr($0, RSTART + 9, RLENGTH - 9); i = index(s, "\",\"version\":\"")
      name = substr(s, 1, i - 1); v = substr(s, i + 13); sub(/"$/, "", v)
      if (v ~ /^[0-9]+\.[0-9]+\.[0-9]+/) print "npm " name " " v }' {} + 2>/dev/null
}

_dfw_c_pnpm_roots() {
  {
    echo "${npm_config_store_dir:-}"
    echo "${PNPM_HOME:-}"
    if [ -n "${XDG_CACHE_HOME:-}" ]; then echo "$XDG_CACHE_HOME/pnpm"; fi
    for _dfw_c_d in .pnpm-store .pnpm-cache .cache/pnpm node_modules/.pnpm; do echo "${CI_PROJECT_DIR:-.}/$_dfw_c_d"; done
  } | sed 's|/*$||' | sort -u
}

_dfw_c_detect_pnpm() { _dfw_c_emit pnpm "$(_dfw_c_pnpm_roots)"; }

_dfw_c_readers="${_dfw_c_readers:-} pnpm"
