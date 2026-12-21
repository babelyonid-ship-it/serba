#!/usr/bin/env bash

# mirrord's iptables guard holds a lock on deploy/gitlab-toolbox until the
# agent pod exits, even with feature.network.incoming set to "off". Serialize
# local callers and wait for terminating agent pods before attaching a new one.

MIRRORD_TOOLBOX_LABEL="app=mirrord,caproni.gitlab.com/target=gitlab-toolbox"

# Ruby File#flock works on Linux and macOS; spawn keeps the lock fd out of descendants.
exec_with_toolbox_mirrord_lock() {
  local lock_file="$1"
  shift

  exec ruby -e '
    lock_path = ARGV.shift
    timeout = Integer(ENV.fetch("MIRRORD_LOCK_WAIT_TIMEOUT", ENV.fetch("MIRRORD_AGENT_WAIT_TIMEOUT", "60")))
    lock_file = File.open(lock_path, File::RDWR | File::CREAT, 0o600)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    waited = false

    until lock_file.flock(File::LOCK_EX | File::LOCK_NB)
      unless waited
        warn "Waiting for another mirrord session on deploy/gitlab-toolbox..."
        waited = true
      end
      if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        abort "ERROR: Timed out after #{timeout}s waiting for another mirrord session on deploy/gitlab-toolbox. Set MIRRORD_LOCK_WAIT_TIMEOUT to wait longer."
      end
      sleep 0.5
    end

    pid = Process.spawn(*ARGV)
    %w[INT TERM].each do |sig|
      Signal.trap(sig) { Process.kill(sig, pid) rescue Errno::ESRCH }
    end
    _, status = Process.wait2(pid)
    exit(status.exitstatus || (status.termsig ? 128 + status.termsig : 1))
  ' "$lock_file" "$@"
}

wait_for_toolbox_mirrord_agent() {
  local timeout="${MIRRORD_AGENT_WAIT_TIMEOUT:-60}"
  local deadline=$((SECONDS + timeout))
  local waited=0

  while true; do
    local active_pods
    active_pods=$("$@" get pods -A \
      -l "$MIRRORD_TOOLBOX_LABEL" \
      --field-selector='status.phase!=Succeeded,status.phase!=Failed' \
      -o name 2>/dev/null || true)

    if [[ -z "$active_pods" ]]; then
      return 0
    fi

    if (( waited == 0 )); then
      echo >&2 "Waiting for previous mirrord agent targeting deploy/gitlab-toolbox to finish..."
      waited=1
    fi

    if (( SECONDS >= deadline )); then
      echo >&2 "ERROR: Timed out after ${timeout}s waiting for mirrord agent pod(s) to finish: ${active_pods}. A process started through mirrord may still be running. Check 'pgrep -fl mirrord'."
      return 1
    fi

    sleep 0.5
  done
}
