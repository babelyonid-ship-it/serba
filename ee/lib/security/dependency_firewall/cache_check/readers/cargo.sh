# Cargo: the registry cache. It reports crates.

# Cargo: <cargo home>/registry/cache/<registry index>/<name>-<version>.crate. A crate name can hold dashes, so the
# version starts at the first -x.y.z, which also keeps prerelease tags and build metadata.
_dfw_c_cargo() {
  find "$1" -type f -name '*.crate' 2>/dev/null | awk '
    { n = split($0, a, "/"); f = a[n]; sub(/\.crate$/, "", f)
      if (!match(f, /-[0-9]+\.[0-9]+\.[0-9]+/)) next
      print "cargo " substr(f, 1, RSTART - 1) " " substr(f, RSTART + 1) }'
}

_dfw_c_cargo_roots() {
  {
    if [ -n "${CARGO_HOME:-}" ]; then echo "$CARGO_HOME/registry/cache"; fi
    echo "${CI_PROJECT_DIR:-.}/.cargo/registry/cache"
  } | sed 's|/*$||' | sort -u
}

_dfw_c_detect_cargo() { _dfw_c_emit cargo "$(_dfw_c_cargo_roots)"; }

_dfw_c_readers="${_dfw_c_readers:-} cargo"
