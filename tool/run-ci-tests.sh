#!/usr/bin/env bash
set -euo pipefail

#
# usage: run-ci-tests.sh [--workers N] [--units u1,u2,...]
#   Runs all omega-core Go test units through a bounded Longest-Processing-Time-First
#   (LPT) dynamic work queue with zero wave barriers, keeping all 8 vCPUs saturated
#   while capping peak memory inside E2_HIGHCPU_8's 8 GB RAM.
#
#   Assumes ./tool/build-stdlib.sh and ./tool/build-fidget.sh have already run.
#

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

WORKERS="${CI_WORKERS:-2}"
GOMAXPROCS_PER_WORKER="${CI_GOMAXPROCS:-4}"
RAYON_THREADS_PER_WORKER="${CI_RAYON_NUM_THREADS:-4}"
GOMEMLIMIT_PER_WORKER="${CI_GOMEMLIMIT:-3000MiB}"
UNITS_CSV=""

while [ $# -gt 0 ]; do
  case "$1" in
    --workers)
      WORKERS="$2"
      shift 2
      ;;
    --workers=*)
      WORKERS="${1#--workers=}"
      shift
      ;;
    --units)
      UNITS_CSV="$2"
      shift 2
      ;;
    --units=*)
      UNITS_CSV="${1#--units=}"
      shift
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

# Ordered Longest-Processing-Time-First (LPT) so slow units start immediately
# and shorter units backfill freed workers with zero wave barriers.
DEFAULT_UNITS=(
  eval-2
  eval-1
  eval-0
  libboxtest
  eval-joints
  other-gpu
  other
  boxsweep-0
  boxsweep-1
  boxsweep-2
  boxsweep-3
  boxsweep-4
  boxsweep-5
  boxsweep-6
  boxsweep-7
  eval-libflattest
  other-swatch
  eval-environment
)

if [ -n "${UNITS_CSV}" ]; then
  IFS=',' read -r -a UNITS <<< "${UNITS_CSV}"
else
  UNITS=("${DEFAULT_UNITS[@]}")
fi

LOG_DIR="$(mktemp -d /tmp/omega-ci-tests.XXXXXX)"
trap 'rm -rf "${LOG_DIR}"' EXIT

run_one_unit() {
  local unit="$1"
  local log_file="${LOG_DIR}/${unit}.log"
  local fail_marker="${LOG_DIR}/${unit}.failed"
  local start_ts end_ts elapsed mins secs rc

  start_ts="$(date +%s)"
  echo "[START] ${unit}"

  set +e
  (
    cd "${ROOT_DIR}"
    export GOMAXPROCS="${GOMAXPROCS_PER_WORKER}"
    export RAYON_NUM_THREADS="${RAYON_THREADS_PER_WORKER}"
    export GOMEMLIMIT="${GOMEMLIMIT_PER_WORKER}"
    export XDG_RUNTIME_DIR="/tmp"
    case "${unit}" in
      eval-0|eval-1|eval-2|other-gpu|other|other-swatch)
        ./tool/check.sh --shard "${unit}" --skip-stdlib
        ;;
      libboxtest)
        go test -timeout 30m ./eval/internal/libboxtest
        ;;
      eval-joints)
        go test -timeout 30m ./eval/joints
        ;;
      eval-libflattest)
        go test -timeout 30m ./eval/internal/libflattest
        ;;
      eval-environment)
        go test -timeout 30m ./eval/internal/environment
        ;;
      boxsweep-[0-7])
        local idx="${unit#boxsweep-}"
        go test -timeout 30m "./eval/internal/boxsweep/shard${idx}"
        ;;
      *)
        echo "Unknown test unit: ${unit}" >&2
        exit 2
        ;;
    esac
  ) > "${log_file}" 2>&1
  rc=$?
  set -e

  end_ts="$(date +%s)"
  elapsed=$((end_ts - start_ts))
  mins=$((elapsed / 60))
  secs=$((elapsed % 60))

  if [ "${rc}" -eq 0 ]; then
    printf '[PASS]  %-14s (%dm%02ds)\n' "${unit}" "${mins}" "${secs}"
  else
    printf '[FAIL]  %-14s (%dm%02ds, exit %d)\n' "${unit}" "${mins}" "${secs}" "${rc}"
    touch "${fail_marker}"
  fi
  return 0
}

export ROOT_DIR LOG_DIR GOMAXPROCS_PER_WORKER RAYON_THREADS_PER_WORKER GOMEMLIMIT_PER_WORKER
export -f run_one_unit

TOTAL_START="$(date +%s)"
echo "==> Running ${#UNITS[@]} test units with ${WORKERS} workers (GOMAXPROCS=${GOMAXPROCS_PER_WORKER}, RAYON_NUM_THREADS=${RAYON_THREADS_PER_WORKER}, GOMEMLIMIT=${GOMEMLIMIT_PER_WORKER})..."

printf '%s\n' "${UNITS[@]}" | xargs -P "${WORKERS}" -I {} bash -ceu 'run_one_unit "$1"' _ {}

TOTAL_END="$(date +%s)"
TOTAL_ELAPSED=$((TOTAL_END - TOTAL_START))
printf '==> Test queue finished in %dm%02ds.\n' "$((TOTAL_ELAPSED / 60))" "$((TOTAL_ELAPSED % 60))"

FAILED_UNITS=()
for unit in "${UNITS[@]}"; do
  if [ -f "${LOG_DIR}/${unit}.failed" ]; then
    FAILED_UNITS+=("${unit}")
  fi
done

if [ "${#FAILED_UNITS[@]}" -gt 0 ]; then
  echo ""
  echo "================================================================="
  echo "FAILED UNITS (${#FAILED_UNITS[@]}): ${FAILED_UNITS[*]}"
  echo "================================================================="
  for unit in "${FAILED_UNITS[@]}"; do
    echo ""
    echo "--- Log for failed unit: ${unit} ---"
    cat "${LOG_DIR}/${unit}.log"
  done
  exit 1
fi

echo "==> All ${#UNITS[@]} test units passed!"
