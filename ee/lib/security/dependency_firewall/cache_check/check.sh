# Checks the packages restored from the CI cache and fails the job on a `blocked` outcome only; anything
# that stops the check prints "not checked" and lets the job run. _dfw_c_main runs in an `||` list, so
# the job's errexit and pipefail cannot end the job from inside it.
_dfw_c_msg() { echo "Dependency Firewall: the packages restored from the CI cache were not checked ($1)."; }

# POST $1 (a file) to the endpoint. Writes the body to $2, the HTTP status to $2.status and, with curl,
# the headers to $2.headers. curl reads the token from a config on stdin, so it is not in the process list;
# wget has no such option. Returns 1 with the transport error on its last line if nothing came back.
_dfw_c_post() {
  _dfw_c_url="${CI_API_V4_URL:-}/projects/${CI_PROJECT_ID:-}/dependency_firewall/evaluate_cache"
  if command -v curl >/dev/null 2>&1; then
    printf 'header = "JOB-TOKEN: %s"\n' "${CI_JOB_TOKEN:-}" |
      curl -sS --connect-timeout 10 --max-time 120 ${CI_SERVER_TLS_CA_FILE:+--cacert "$CI_SERVER_TLS_CA_FILE"} -K - -X POST \
        -H 'Content-Type: application/json' --data-binary "@$1" -D "$2.headers" -o "$2" \
        -w '%{http_code}' "$_dfw_c_url" >"$2.status" 2>"$2.err" ||
      {
        tail -n 1 "$2.err"
        return 1
      }
    return 0
  fi
  # -S prints the response headers on stderr: all of them with GNU wget, only the status line with BusyBox.
  _dfw_c_ok=0
  wget -q -S -t 1 -T 120 ${CI_SERVER_TLS_CA_FILE:+--ca-certificate="$CI_SERVER_TLS_CA_FILE"} --header="JOB-TOKEN: ${CI_JOB_TOKEN:-}" --header='Content-Type: application/json' \
    --post-file="$1" -O "$2" "$_dfw_c_url" 2>"$2.err" && _dfw_c_ok=1
  sed -n 's/^ *\([Xx]-[Rr]equest-[Ii][Dd]:.*\)/\1/p' "$2.err" >"$2.headers"
  if [ "$_dfw_c_ok" -eq 1 ]; then
    echo 200 >"$2.status"
    return 0
  fi
  # The last status line of the response, or the last line when no response came back.
  _dfw_c_status=$(sed -n 's/^ *\(HTTP\/[0-9.]* [0-9][0-9][0-9].*\)/\1/p' "$2.err" | tail -n 1 | tr -d '\r')
  echo "${_dfw_c_status:-$(tail -n 1 "$2.err")}"
  return 1
}

# Prints a debug line when DEPENDENCY_FIREWALL_DEBUG is true.
_dfw_c_debug() {
  if [ "${DEPENDENCY_FIREWALL_DEBUG:-}" = true ]; then echo "Dependency Firewall (debug): $1"; fi
  return 0
}

# True when the last request of _dfw_c_check_chunk was answered with a 429. wget has no response status for an
# error, so its 429 is read from the status line in the error, which starts with HTTP/. A transport error that
# only holds the number, such as "429 bytes received", does not count.
_dfw_c_throttled() {
  case "$_dfw_c_posted:$(cat "$_dfw_c_w.response.status" 2>/dev/null || true):$_dfw_c_err" in
    1:429:* | 0:*:HTTP/*" 429" | 0:*:HTTP/*" 429 "*) return 0 ;;
  esac
  return 1
}

# Phase 3, one chunk ($1 is its file). Runs in the background, so it only writes files:
# "$_dfw_c_dir/work/<chunk>.out" is the log, ".state" is "blocked", "ok" or "unchecked".
_dfw_c_check_chunk() {
  _dfw_c_w="$_dfw_c_dir/work/${1##*/}"
  _dfw_c_count=$(wc -l <"$1" | tr -d ' ')
  _dfw_c_t0=$(date +%s 2>/dev/null || echo 0)
  awk 'BEGIN { printf "{\"packages\":[" }
    { printf "%s{\"ecosystem\":\"%s\",\"name\":\"%s\",\"version\":\"%s\"}", (NR > 1 ? "," : ""), $1, $2, $3 }
    END { printf "]}" }' "$1" >"$_dfw_c_w.body"
  # A 429 means the rate limit bucket is full for now, so the request is tried again twice, 30 seconds apart.
  # The window is 60 seconds from the pipeline's first request, so the last try comes 60 seconds after the first 429.
  _dfw_c_try=0
  while :; do
    if _dfw_c_err=$(_dfw_c_post "$_dfw_c_w.body" "$_dfw_c_w.response"); then _dfw_c_posted=1; else _dfw_c_posted=0; fi
    _dfw_c_throttled || break
    [ "$_dfw_c_try" -lt 2 ] || break
    _dfw_c_try=$((_dfw_c_try + 1))
    sleep 30
  done
  # A chunk that gave up on a 429 tells _dfw_c_wave_done to start no new wave, so the check adds at most one
  # round of tries (60 seconds) for each wave that ran before it.
  if _dfw_c_throttled; then echo throttled >"$_dfw_c_w.throttled"; fi
  # GitLab returns the correlation id of the request, which names its lines in the server logs.
  _dfw_c_rid=$(sed -n 's/^[Xx]-[Rr]equest-[Ii][Dd]: *//p' "$_dfw_c_w.response.headers" 2>/dev/null | tr -d '\r' | head -n 1 || true)
  _dfw_c_ref="${_dfw_c_rid:+, request id $_dfw_c_rid}"
  if [ "$_dfw_c_posted" -eq 1 ]; then
    _dfw_c_code=$(cat "$_dfw_c_w.response.status" 2>/dev/null || true)
    tr -d '\n' <"$_dfw_c_w.response" >"$_dfw_c_w.flat"
    : >"$_dfw_c_w.out"
    case "$_dfw_c_code" in
      2??)
        # Display only: this extraction splits on braces, so a `reason` that holds one is printed raw. The job
        # result comes from the outcome checks below, which do not depend on it.
        { grep -o '{[^{}]*"reason"[^{}]*}' "$_dfw_c_w.flat" || true; } | while IFS= read -r _dfw_c_finding; do
          printf '%s\n' "$_dfw_c_finding" |
            sed -n 's/.*"name" *: *"\([^"]*\)".*"version" *: *"\([^"]*\)".*"outcome" *: *"\([^"]*\)".*"reason" *: *"\(.*\)"[^"]*$/  \3: \1@\2 from the CI cache. \4/p' |
            grep . || echo "  $_dfw_c_finding"
        done >"$_dfw_c_w.out"
        # A blocked outcome anywhere counts, whatever the key order. The escaped quotes of a `reason` text
        # cannot match, since the pattern needs the bare quotes of a JSON key.
        if grep -q '"outcome" *: *"blocked"' "$_dfw_c_w.flat"; then
          echo blocked >"$_dfw_c_w.state"
        elif grep -q -e '"outcome" *: *"allowed"' -e '"outcome" *: *"warned"' "$_dfw_c_w.flat"; then
          echo ok >"$_dfw_c_w.state"
        else
          _dfw_c_msg "$_dfw_c_count packages: unexpected response (HTTP $_dfw_c_code$_dfw_c_ref)" >>"$_dfw_c_w.out"
          echo unchecked >"$_dfw_c_w.state"
        fi
        ;;
      *)
        # The server's own explanation, from its error code and message.
        _dfw_c_why=$(sed -n 's/.*"code" *: *"\([^"]*\)".*/\1/p; s/.*"message" *: *"\([^"]*\)".*/\1/p' "$_dfw_c_w.flat" | head -n 2 | tr '\n' ' ' | sed 's/ *$//')
        _dfw_c_msg "$_dfw_c_count packages: HTTP ${_dfw_c_code:-unknown}${_dfw_c_why:+, $_dfw_c_why}$_dfw_c_ref" >"$_dfw_c_w.out"
        echo unchecked >"$_dfw_c_w.state"
        ;;
    esac
    _dfw_c_debug "chunk ${1##*/}: $_dfw_c_count packages, HTTP ${_dfw_c_code:-unknown}, $(($(date +%s 2>/dev/null || echo 0) - _dfw_c_t0))s${_dfw_c_ref}" >>"$_dfw_c_w.out"
  else
    _dfw_c_msg "$_dfw_c_count packages: ${_dfw_c_err:-request failed}$_dfw_c_ref" >"$_dfw_c_w.out"
    echo unchecked >"$_dfw_c_w.state"
  fi
}

# Waits for the chunks started so far, and stops starting new ones when none of the last wave was checked.
_dfw_c_wave_done() {
  # shellcheck disable=SC2086 # split the pid list
  wait $_dfw_c_pids
  _dfw_c_ok=0
  # shellcheck disable=SC2086 # split the chunk names, which hold no spaces
  for _dfw_c_f in $_dfw_c_wave; do
    case "$(cat "$_dfw_c_dir/work/$_dfw_c_f.state" 2>/dev/null || true)" in blocked | ok) _dfw_c_ok=1 ;; esac
    [ ! -f "$_dfw_c_dir/work/$_dfw_c_f.throttled" ] || _dfw_c_ok=0 _dfw_c_throttled=1
  done
  { [ "$_dfw_c_ok" -eq 1 ] && [ "${_dfw_c_throttled:-0}" -eq 0 ]; } || _dfw_c_stopped=1
  _dfw_c_pids=
  _dfw_c_wave=
  _dfw_c_inflight=0
}

# Runner restores a cache unless its policy is `push`, so the job restores nothing only when every variable
# the processor listed in _dfw_c_policy_vars is `push`. An empty list means the config already says a cache
# is restored.
_dfw_c_restores_cache() {
  for _dfw_c_pv in ${_dfw_c_policy_vars:-}; do
    case "$_dfw_c_pv" in *[!A-Za-z0-9_]*) return 0 ;; esac
    eval "_dfw_c_pval=\${$_dfw_c_pv:-}"
    # shellcheck disable=SC2154 # set by the eval
    [ "$_dfw_c_pval" = push ] || return 0
  done
  [ -z "${_dfw_c_policy_vars:-}" ]
}

_dfw_c_main() {
  if ! _dfw_c_restores_cache; then
    _dfw_c_debug "no cache is restored (the cache policy is push), so nothing was checked"
    return 0
  fi
  for _dfw_c_tool in awk sort find split wc grep sed tr head cat mktemp; do
    command -v "$_dfw_c_tool" >/dev/null 2>&1 || {
      _dfw_c_msg "$_dfw_c_tool is not available"
      return 0
    }
  done
  # mktemp -d makes a private directory with an unpredictable name, so a planted path or symlink is not used.
  _dfw_c_dir=$(mktemp -d "${TMPDIR:-/tmp}/dfw-cache-check.XXXXXX" 2>/dev/null) ||
    {
      _dfw_c_msg "no temporary directory"
      return 0
    }
  mkdir "$_dfw_c_dir/chunks" "$_dfw_c_dir/work" || {
    _dfw_c_msg "no temporary directory"
    return 0
  }

  _dfw_c_list_packages
  if [ "$_dfw_c_total" -eq 0 ]; then
    if [ "$_dfw_c_skipped" -gt 0 ]; then
      echo "Dependency Firewall: $_dfw_c_skipped entries restored from the CI cache were skipped (unsupported name, version or length)."
    fi
    rm -rf "$_dfw_c_dir"
    return 0
  fi
  if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
    _dfw_c_msg "neither curl nor wget is available"
    rm -rf "$_dfw_c_dir"
    return 0
  fi
  # BusyBox wget does not verify TLS certificates, and would send the job token to an unverified server.
  if ! command -v curl >/dev/null 2>&1; then
    case "$(wget --help 2>&1)" in
      *BusyBox*)
        _dfw_c_msg "curl is not available, and BusyBox wget cannot verify the GitLab certificate"
        rm -rf "$_dfw_c_dir"
        return 0
        ;;
    esac
  fi

  echo "Dependency Firewall: checking $_dfw_c_total packages restored from the CI cache."
  _dfw_c_debug "caches found: $(tr '\n' ',' <"$_dfw_c_dir/detected")"
  _dfw_c_debug "packages per ecosystem: $(awk '{ c[$1]++ } END { for (e in c) printf "%s=%d ", e, c[e] }' "$_dfw_c_dir/packages")"
  # One list per ecosystem, so a change in one cache does not retire another's stored verdict, then
  # 500 per call: the request is evaluated one package at a time, so that keeps it under the timeout.
  awk -v d="$_dfw_c_dir" '{ print > (d "/eco." $1) }' "$_dfw_c_dir/packages"
  for _dfw_c_eco in "$_dfw_c_dir"/eco.*; do
    split -l 500 "$_dfw_c_eco" "$_dfw_c_dir/chunks/${_dfw_c_eco##*/}."
  done
  # At most four requests in flight, so a project with many caches does not flood the endpoint. If a whole
  # wave fails (the server is down or hanging), the rest is not tried: each wave can cost a full timeout.
  _dfw_c_pids=
  _dfw_c_wave=
  _dfw_c_inflight=0
  _dfw_c_stopped=0
  for _dfw_c_chunk in "$_dfw_c_dir"/chunks/*; do
    if [ "$_dfw_c_stopped" -eq 1 ]; then
      echo unchecked >"$_dfw_c_dir/work/${_dfw_c_chunk##*/}.state"
      continue
    fi
    _dfw_c_check_chunk "$_dfw_c_chunk" &
    _dfw_c_pids="$_dfw_c_pids $!"
    _dfw_c_wave="$_dfw_c_wave ${_dfw_c_chunk##*/}"
    _dfw_c_inflight=$((_dfw_c_inflight + 1))
    if [ "$_dfw_c_inflight" -ge 4 ]; then
      _dfw_c_wave_done
    fi
  done
  if [ "$_dfw_c_inflight" -gt 0 ]; then _dfw_c_wave_done; fi
  _dfw_c_blocked=0
  _dfw_c_unchecked=0
  # Printed in order after everything finished, so the job log is not interleaved. A chunk whose worker
  # died has no state file and counts as unchecked.
  for _dfw_c_chunk in "$_dfw_c_dir"/chunks/*; do
    _dfw_c_w="$_dfw_c_dir/work/${_dfw_c_chunk##*/}"
    cat "$_dfw_c_w.out" 2>/dev/null || true
    case "$(cat "$_dfw_c_w.state" 2>/dev/null || true)" in
      blocked) _dfw_c_blocked=1 ;;
      ok) ;;
      *) _dfw_c_unchecked=$((_dfw_c_unchecked + $(wc -l <"$_dfw_c_chunk" | tr -d ' '))) ;;
    esac
  done
  echo "Dependency Firewall: checked $((_dfw_c_total - _dfw_c_unchecked)) of $_dfw_c_total packages restored from the CI cache."
  if [ "$_dfw_c_unchecked" -gt 0 ]; then
    echo "Dependency Firewall: WARNING: $_dfw_c_unchecked of $_dfw_c_total packages restored from the CI cache were not evaluated against your policies. The job continues."
  fi
  if [ "$_dfw_c_skipped" -gt 0 ]; then
    echo "Dependency Firewall: $_dfw_c_skipped entries restored from the CI cache were skipped (unsupported name, version or length)."
  fi
  rm -rf "$_dfw_c_dir"
  if [ "$_dfw_c_blocked" -eq 1 ]; then
    echo "Dependency Firewall: blocked packages were restored from the CI cache. Update the dependency, or clear the runner cache, and run the job again."
    exit 1
  fi
  return 0
}

_dfw_c_main || _dfw_c_msg "unexpected error"
# Leave the job's shell as it was.
for _dfw_c_r in $_dfw_c_readers; do
  unset -f "_dfw_c_$_dfw_c_r" "_dfw_c_${_dfw_c_r}_roots" "_dfw_c_detect_$_dfw_c_r"
done
unset -f _dfw_c_msg _dfw_c_debug _dfw_c_emit _dfw_c_detect _dfw_c_collect _dfw_c_list_packages _dfw_c_post \
  _dfw_c_throttled _dfw_c_check_chunk _dfw_c_wave_done _dfw_c_restores_cache _dfw_c_main
unset _dfw_c_readers _dfw_c_r _dfw_c_dir _dfw_c_tool _dfw_c_total _dfw_c_skipped _dfw_c_n _dfw_c_reader _dfw_c_root \
  _dfw_c_real _dfw_c_d _dfw_c_url _dfw_c_w _dfw_c_count _dfw_c_err _dfw_c_finding _dfw_c_eco _dfw_c_chunk \
  _dfw_c_inflight _dfw_c_blocked _dfw_c_unchecked _dfw_c_pids _dfw_c_wave _dfw_c_stopped _dfw_c_ok _dfw_c_f \
  _dfw_c_policy_vars _dfw_c_pv _dfw_c_pval _dfw_c_try _dfw_c_throttled
true
