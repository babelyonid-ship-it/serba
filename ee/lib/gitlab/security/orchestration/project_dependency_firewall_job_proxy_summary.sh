_dfw="/tmp/dfw-glab-${CI_JOB_ID:-job}"
if [ -x "$_dfw/bin/dfw-glab" ]; then _dfw_glab="$_dfw/bin/dfw-glab"; else _dfw_glab=glab; fi
if command -v "$_dfw_glab" >/dev/null 2>&1; then
  if [ -n "${DFW_QUIET:-}" ]; then
    _dfw_rc=0
    _dfw_sum="$(GLAB_ENABLE_CI_AUTOLOGIN=true "$_dfw_glab" dependency-firewall ci-summary 2>&1)" || _dfw_rc=$?
    [ "$_dfw_rc" -ne 3 ] || printf '%s\n' "$_dfw_sum"
  else
    GLAB_ENABLE_CI_AUTOLOGIN=true "$_dfw_glab" dependency-firewall ci-summary || true
  fi
  # The proxy is detached, so on a persistent runner it outlives the job unless stopped. `stop` also
  # removes its CA from the system trust store, and finds both through the state dir the bootstrap pinned.
  if [ -d "$_dfw/proxy" ]; then
    GLAB_DF_JOB_PROXY_STATE_DIR="$_dfw/proxy" "$_dfw_glab" dependency-firewall job-proxy stop >/dev/null 2>&1 || true
  fi
fi
rm -rf "$_dfw"
