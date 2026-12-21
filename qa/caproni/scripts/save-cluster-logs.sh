#!/usr/bin/env bash
# Shim: caproni logs is edit-mode only, so this shells out to kubectl
# No set -e: after_script runs when things already broke

set -uo pipefail

NAMESPACE="${NAMESPACE:-gitlab}"
LOG_DIR="${LOG_DIR:-${CI_PROJECT_DIR:-.}/qa/tmp/cluster-logs}"

# From this script's location: after_script starts in an unknown directory
CAPRONI_CONFIG="${CAPRONI_CONFIG:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/caproni.yaml}"
# By path, not `command caproni`: bash 3.2 execs `command` in a backgrounded function,
# which ends the function after its first call
CAPRONI_BIN="$(command -v caproni)"
caproni() { "${CAPRONI_BIN}" -c "${CAPRONI_CONFIG}" "$@"; }

# after_script loses before_script exports, and the OIDC consumer fragment requires these
for var in QA_OIDC_CLIENT_ID QA_OIDC_CLIENT_SECRET QA_OIDC_IDP_URL QA_OIDC_CONSUMER_URL; do
  export "${var}=${!var:-unused}"
done

mkdir -p "${LOG_DIR}"

echo "Saving cluster diagnostics to ${LOG_DIR}"

# One kubectl call per container took 40 to 60s in a row, so run them in batches
LOG_CONCURRENCY="${LOG_CONCURRENCY:-8}"
started_at=$(date +%s)

save_container_logs() {
  local pod="$1" container="$2"

  caproni kubectl -n "${NAMESPACE}" logs "${pod}" -c "${container}" --tail=-1 \
    >"${LOG_DIR}/${pod}.${container}.log" 2>>"${LOG_DIR}/caproni-stderr.log" || true
  # A restarted container's last run, which shows why it stopped
  local previous="${LOG_DIR}/${pod}.${container}.previous.log"
  caproni kubectl -n "${NAMESPACE}" logs "${pod}" -c "${container}" --previous --tail=-1 \
    >"${previous}" 2>/dev/null || rm -f "${previous}"
}

# stderr split off: caproni warnings would read like cluster errors
caproni kubectl -n "${NAMESPACE}" get events --sort-by=.metadata.creationTimestamp \
  >"${LOG_DIR}/events.log" 2>>"${LOG_DIR}/caproni-stderr.log" &
caproni kubectl -n "${NAMESPACE}" get pods -o wide \
  >"${LOG_DIR}/pods.log" 2>>"${LOG_DIR}/caproni-stderr.log" &
caproni kubectl -n "${NAMESPACE}" describe pods \
  >"${LOG_DIR}/pods-describe.log" 2>>"${LOG_DIR}/caproni-stderr.log" &

# One line per pod: its name, then its init containers and containers
pod_containers='{range .items[*]}{.metadata.name}{range .spec.initContainers[*]}{" "}{.name}{end}{range .spec.containers[*]}{" "}{.name}{end}{"\n"}{end}'
pods=$(caproni kubectl -n "${NAMESPACE}" get pods -o jsonpath="${pod_containers}" 2>/dev/null) || pods=""

running=0
while read -r pod containers; do
  [ -n "${pod}" ] || continue

  for container in ${containers}; do
    save_container_logs "${pod}" "${container}" &
    running=$((running + 1))
    # wait -n would keep the pool full, but it needs bash 4.3
    if [ "${running}" -ge "${LOG_CONCURRENCY}" ]; then
      wait
      running=0
    fi
  done
done <<<"${pods}"

wait

echo "Saved logs for $(find "${LOG_DIR}" -name '*.log' | wc -l | tr -d ' ') containers and reports in $(($(date +%s) - started_at))s"
