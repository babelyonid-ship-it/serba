# Go: the module cache. It reports Go modules.

# Go: <module cache>/cache/download/<module>/@v/<version>.zip, with each uppercase letter of the module path
# written as ! and the lowercase letter, so github.com/!masterminds/semver/v3 is github.com/Masterminds/semver/v3.
# The version keeps its v, as in v3.2.1, and is escaped the same way: v2.0.0-!r!c1 is v2.0.0-RC1.
# $1 is the cache/download directory.
_dfw_c_go() {
  find "$1" -type f -name '*.zip' -path '*/@v/*' 2>/dev/null | awk -v r="$1/" '
    { p = substr($0, length(r) + 1); i = index(p, "/@v/"); if (i == 0) next
      mod = substr(p, 1, i - 1); v = substr(p, i + 4); sub(/\.zip$/, "", v)
      if (v !~ /^v[0-9]/) next
      while (match(mod, /![a-z]/)) mod = substr(mod, 1, RSTART - 1) toupper(substr(mod, RSTART + 1, 1)) substr(mod, RSTART + 2)
      while (match(v, /![a-z]/)) v = substr(v, 1, RSTART - 1) toupper(substr(v, RSTART + 1, 1)) substr(v, RSTART + 2)
      print "golang " mod " " v }'
}

_dfw_c_go_roots() {
  {
    echo "${GOMODCACHE:-}"
    # GOPATH is a list, and the module cache is in its first entry.
    if [ -n "${GOPATH:-}" ]; then echo "${GOPATH%%:*}/pkg/mod"; fi
    echo "${CI_PROJECT_DIR:-.}/.go/pkg/mod"
  } | sed 's|/*$||' | sort -u
}

_dfw_c_detect_go() { _dfw_c_emit go "$(_dfw_c_go_roots)" /cache/download; }

_dfw_c_readers="${_dfw_c_readers:-} go"
