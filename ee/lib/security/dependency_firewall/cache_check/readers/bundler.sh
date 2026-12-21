# Bundler: installed gems.

# Bundler: installed gems have <name>-<version>[-<platform>].gemspec under specifications/. The name
# ends at the first dash followed by a digit.
_dfw_c_bundler() {
  find "$1" -type f -name '*.gemspec' -path '*/specifications/*' 2>/dev/null | awk '
    { n = split($0, a, "/"); f = a[n]; sub(/\.gemspec$/, "", f)
      if (!match(f, /-[0-9]/)) next
      v = substr(f, RSTART + 1); sub(/-.*/, "", v)
      print "gem " substr(f, 1, RSTART - 1) " " v }'
}

_dfw_c_bundler_roots() {
  {
    echo "${BUNDLE_PATH:-}"
    for _dfw_c_d in vendor/bundle vendor/ruby; do echo "${CI_PROJECT_DIR:-.}/$_dfw_c_d"; done
  } | sed 's|/*$||' | sort -u
}

_dfw_c_detect_bundler() { _dfw_c_emit bundler "$(_dfw_c_bundler_roots)"; }

_dfw_c_readers="${_dfw_c_readers:-} bundler"
