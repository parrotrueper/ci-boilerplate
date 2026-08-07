#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=/dev/null
. ci/functions.sh

trap 'err "ERROR at $0 line ${BASH_LINENO[0]}. Exiting."; exit 1' ERR

usage() {
  cat <<EOF
Usage: $0 [-h] [-t TARGET] [-j JOBS] [-o OUTPUT_DIR]

Benchmark ./scripts/run-tests.sh against multiple -j values.

Options:
  -h            Show this help message.
  -t TARGET     Test target to benchmark (default: ALL-serial).
  -j JOBS       Comma- or space-separated list of job values to try.
                Default: 4,8,12,16,20
  -o OUTPUT_DIR Directory to save logs and summary (default: ./reports/benchmark).

Example:
  $0 -t ALL-serial -j 4,8,12,16 -o ./reports/benchmark
EOF
}

target="ALL-serial"
num_of_jobs=(4 8 12 16 20)
output_dir="./reports/benchmark"

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    -t)
      shift
      target="$1"
      shift
      ;;
    -j)
      shift
      if [[ $# -eq 0 ]]; then
        echo "ERROR: Missing argument for -j" >&2
        usage
        exit 1
      fi
      IFS=',' read -ra num_of_jobs <<< "$1"
      shift
      ;;
    -o)
      shift
      output_dir="$1"
      shift
      ;;
    *)
      echo "ERROR: Unknown option: $1" >&2
      usage
      exit 1
      ;;
  esac
done

mkdir -p "${output_dir}"

echo "Benchmarking ./scripts/run-tests.sh -t ${target}"
echo "Output directory: ${output_dir}"
echo "Job values: ${num_of_jobs[*]}"
echo

run_benchmark() {
  local jobs="$1"
  local out_dir="${output_dir}/j${jobs}"
  mkdir -p "${out_dir}"
  local log_file="${out_dir}/run-tests-j${jobs}.log"
  local time_file="${out_dir}/run-tests-j${jobs}.time"

  echo "=== Running with -j ${jobs} ==="
  echo "Logs: ${log_file}"
  echo "Timing: ${time_file}"

  local rc=0
  local time_bin=""
  if command -v time >/dev/null 2>&1; then
    local time_type
    time_type="$(type -t time 2>/dev/null || true)"
    if [[ "${time_type}" == file ]]; then
      time_bin="$(command -v time)"
    fi
  elif command -v gtime >/dev/null 2>&1; then
    time_bin="$(command -v gtime)"
  fi

  if [[ -n "${time_bin}" ]]; then
    "${time_bin}" -f "real=%e user=%U sys=%S maxrss=%M" -o "${time_file}" \
      ./scripts/run-tests.sh -t "${target}" -j "${jobs}" >"${log_file}" 2>&1 || rc=$?
  else
    TIMEFORMAT=$'real=%R\nuser=%U\nsys=%S'
    { time ./scripts/run-tests.sh -t "${target}" -j "${jobs}" >"${log_file}" 2>&1; } 2>"${time_file}" || rc=$?
  fi

  if [[ ${rc} -ne 0 ]]; then
    echo "WARNING: run-tests.sh failed for -j ${jobs}. See ${log_file}" >&2
  fi

  awk 'BEGIN { OFS="," } /^real=/ { real=$1 } /^user=/ { user=$1 } /^sys=/ { sys=$1 } /^maxrss=/ { maxrss=$1 } END { print real, user, sys, maxrss }' "${time_file}" > "${out_dir}/summary.csv"
}

for jobs in "${num_of_jobs[@]}"; do
  run_benchmark "${jobs}"
done

echo
printf '%-8s %-8s %-8s %-8s %-8s\n' "num_of_jobs" "REAL" "USER" "SYS" "MAXRSS"
for jobs in "${num_of_jobs[@]}"; do
  summary_file="${output_dir}/j${jobs}/summary.csv"
  if [[ -f "${summary_file}" ]]; then
    IFS=',' read -r real user sys maxrss < "${summary_file}"
    printf '%-8s %-8s %-8s %-8s %-8s\n' "${jobs}" "${real}" "${user}" "${sys}" "${maxrss}"
  else
    printf '%-8s %-8s\n' "${jobs}" "FAILED"
  fi
done
