# npm: packages installed in node_modules, the ones `npx` installs, and the tarballs in the npm cache.

# npm: .package-lock.json is the hidden lockfile npm writes, so no node is needed to read it. npm copies the
# indentation of package.json into it, so an entry's own indentation says where its fields and its end are.
# $1 is its path. Linked workspaces have no version, and the dependencies of a workspace sit under
# "<workspace>/node_modules/". Nested copies are named by their last node_modules segment, and an alias
# (`"name"` inside the entry) is checked as the package it points at.
# $1 can also be the index of an npm cache, <cache>/_cacache/index-v5, which `npm ci --cache .npm --prefer-offline`
# installs from without asking the registry. Each file holds one line for each request, and a tarball's key is
# make-fetch-happen:request-cache:<registry>/<name>/-/<file>-<version>.tgz. An entry with a null integrity is a
# deletion. The other keys are package metadata, not installed packages.
_dfw_c_npm() {
  if [ -d "$1" ]; then
    find "$1" -type f -exec awk '
      function flush(  k) { for (k in out) print out[k]; for (k in out) delete out[k] }
      FNR == 1 { flush() }
      { if (!match($0, /"key":"make-fetch-happen:request-cache:[^"]*\.tgz"/)) next
        k = substr($0, RSTART + 7, RLENGTH - 8); fk = k
        if ($0 ~ /"integrity":null/) { delete out[fk]; next }
        sub(/^make-fetch-happen:request-cache:[a-z]+:\/\/[^\/]*\//, "", k)
        gsub(/%2[fF]/, "/", k); gsub(/%40/, "@", k)
        i = index(k, "/-/"); if (i == 0) next
        n = split(substr(k, 1, i - 1), a, "/"); u = a[n]; name = u
        if (n > 1 && a[n - 1] ~ /^@/) name = a[n - 1] "/" u
        f = substr(k, i + 3); sub(/\.tgz$/, "", f)
        if (index(f, name "-") == 1) f = substr(f, length(name) + 2)
        else if (index(f, u "-") == 1) f = substr(f, length(u) + 2)
        else next
        out[fk] = "npm " name " " f }
      END { flush() }' {} + 2>/dev/null
    return 0
  fi
  [ -f "$1" ] || return 0
  awk '
    function flush() { if (n != "" && v != "") print "npm " (an != "" ? an : n) " " v; n = ""; v = ""; an = ""; ind = "" }
    /^[ \t]*"([^"]*\/)?node_modules\// { flush(); ind = $0; sub(/[^ \t].*/, "", ind); n = $0; sub(/^[ \t]*"/, "", n); sub(/".*/, "", n); sub(/.*node_modules\//, "", n); next }
    n != "" && ($0 == ind "}" || $0 == ind "},") { flush(); next }
    n != "" && v == "" && /^[ \t]*"version": "/ { v = $0; sub(/^[ \t]*"version": "/, "", v); sub(/".*/, "", v) }
    n != "" && an == "" && /^[ \t]*"name": "/ { an = $0; sub(/^[ \t]*"name": "/, "", an); sub(/".*/, "", an) }
    END { flush() }
  ' "$1"
}

# The project's node_modules, and `npx` packages: npm installs those in <npm cache>/_npx/<hash>/node_modules,
# and the cache is `.npm/` in GitLab's own example. `npm_config_cache` is read too: it only counts when it
# points into the project directory, because an image's own cache is not a restored CI cache.
_dfw_c_detect_npm() {
  if [ -f "${CI_PROJECT_DIR:-.}/node_modules/.package-lock.json" ]; then
    echo "npm ${CI_PROJECT_DIR:-.}/node_modules/.package-lock.json"
  fi
  {
    echo "${npm_config_cache:-}"
    echo "${NPM_CONFIG_CACHE:-}"
    echo "${CI_PROJECT_DIR:-.}/.npm"
  } | sed 's|/*$||' | sort -u | while IFS= read -r _dfw_c_d; do
    case "$_dfw_c_d" in
      "${CI_PROJECT_DIR:-.}"/*) ;;
      *) continue ;;
    esac
    # The npx packages and the index are read from the resolved cache root, so a cache that resolves outside
    # the project is skipped.
    _dfw_c_real=$(cd "$_dfw_c_d" 2>/dev/null && pwd -P) || continue
    _dfw_c_proj=$(cd "${CI_PROJECT_DIR:-.}" 2>/dev/null && pwd -P) || continue
    case "$_dfw_c_real" in
      "$_dfw_c_proj"/*) ;;
      *) continue ;;
    esac
    for _dfw_c_f in "$_dfw_c_real"/_npx/*/node_modules/.package-lock.json; do
      if [ -f "$_dfw_c_f" ]; then echo "npm $_dfw_c_f"; fi
    done
    _dfw_c_emit npm "$_dfw_c_d" /_cacache/index-v5
  done
  return 0
}

_dfw_c_readers="${_dfw_c_readers:-} npm"
