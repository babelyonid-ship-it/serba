# The package listing, shared by every caller. A caller sets _dfw_c_dir (a private, writable directory it
# removes itself), loads the readers in readers/, then calls _dfw_c_list_packages. A reader is two functions:
#   _dfw_c_<name> <root>   prints "ecosystem name version" lines for the cache under <root>;
#   _dfw_c_detect_<name>   prints "<name> <root>" for each cache of that kind that exists;
# and registers itself by appending <name> to _dfw_c_readers. Nothing here knows a reader by name.
# Roots are where each tool usually keeps its cache, plus the variables that move it. Variables that only say
# where an image keeps its own packages (GEM_HOME, VIRTUAL_ENV) are left out: those are not the cache.

# Prints "reader root" for each directory in the newline-separated list $2 that holds the optional
# subpath $3. The root is resolved (pwd -P), because find does not enter a root that is a symlink.
# shellcheck disable=SC2317,SC2329 # only the readers' detect functions call this, and those are called by name
_dfw_c_emit() {
  printf '%s\n' "$2" | while IFS= read -r _dfw_c_root; do
    [ -n "$_dfw_c_root" ] || continue
    # A restored CI cache is always inside the project directory. A root outside it, such as one a variable
    # sets in the image, holds the image's own packages.
    case "$_dfw_c_root" in
      "${CI_PROJECT_DIR:-.}" | "${CI_PROJECT_DIR:-.}"/*) ;;
      /*) continue ;;
    esac
    _dfw_c_real=$(cd "$_dfw_c_root${3:-}" 2>/dev/null && pwd -P) || continue
    # A symlink inside the project can point out of it, and that target is not a restored cache either.
    _dfw_c_proj=$(cd "${CI_PROJECT_DIR:-.}" 2>/dev/null && pwd -P) || continue
    case "$_dfw_c_real" in
      "$_dfw_c_proj" | "$_dfw_c_proj"/*) echo "$1 $_dfw_c_real" ;;
    esac
  done
  return 0
}

# Phase 1. One "reader [root]" line per cache found; a package manager can have several roots.
_dfw_c_detect() {
  for _dfw_c_r in $_dfw_c_readers; do "_dfw_c_detect_$_dfw_c_r"; done
  return 0
}

# Phase 2. Each reader writes its own file; all finish before the lists are merged.
_dfw_c_collect() {
  _dfw_c_n=0
  _dfw_c_pids=
  while read -r _dfw_c_reader _dfw_c_root; do
    _dfw_c_n=$((_dfw_c_n + 1))
    "_dfw_c_$_dfw_c_reader" "$_dfw_c_root" >"$_dfw_c_dir/list.$_dfw_c_n" 2>/dev/null </dev/null &
    _dfw_c_pids="$_dfw_c_pids $!"
  done <"$_dfw_c_dir/detected"
  # Only these readers: a bare `wait` would also wait for anything the job started in the background.
  # shellcheck disable=SC2086 # split the pid list
  if [ -n "$_dfw_c_pids" ]; then wait $_dfw_c_pids; fi
  cat "$_dfw_c_dir"/list.* 2>/dev/null || true
  return 0
}

# Writes "$_dfw_c_dir/packages" (sorted, unique "ecosystem name version" lines) and sets _dfw_c_total and
# _dfw_c_skipped. The server rejects a whole request over one name or version longer than 255 characters,
# so those are dropped here, and so is anything outside the characters the readers can produce.
_dfw_c_list_packages() {
  _dfw_c_detect >"$_dfw_c_dir/detected"
  _dfw_c_collect | sort -u >"$_dfw_c_dir/raw"
  awk 'NF == 3 && length($2) <= 255 && length($3) <= 255 && $2 ~ /^[A-Za-z0-9@._:\/+~-]+$/ && $3 ~ /^[A-Za-z0-9@._+~-]+$/' \
    "$_dfw_c_dir/raw" >"$_dfw_c_dir/packages"
  _dfw_c_total=$(wc -l <"$_dfw_c_dir/packages" | tr -d ' ')
  _dfw_c_skipped=$(($(wc -l <"$_dfw_c_dir/raw" | tr -d ' ') - _dfw_c_total))
}
