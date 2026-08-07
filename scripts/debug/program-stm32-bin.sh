#!/usr/bin/env bash
# Exit on error
set -euo pipefail

# Error handling
trap 'printf "\n\nERROR at $0 line $LINENO. Exiting.\n\n"' ERR

# shellcheck source=/dev/null
. ci/functions.sh

# This script wraps st-flash for programming an arm .bin file
# It retries once if the device isn't detected, which can happen if the ST-LINK
# is temporarily in a bad state (common inside containers / after other tools).

target_binfile="$1"
ADDR="$2"

if [[ ! -f "${target_binfile}" ]]; then
  fatal 1 "Binary not found: ${target_binfile}" >&2
fi

for attempt in 1 2; do
  info "Attempt ${attempt}: programming ${target_binfile} @ ${ADDR}"
  if st-flash --reset write "${target_binfile}" "${ADDR}"; then
    info "Programming successful"
    exit 0
  fi

  error "st-flash failed (device not found)."
  error "  -> Try unplugging/replugging the ST-LINK and rerun this task."
  sleep 1
done

error "Giving up after 2 attempts."
exit 1
