#!/usr/bin/env bash

# Exit on error
set -eEuo pipefail

# shellcheck source=/dev/null
. ci/functions.sh

# Error handling
trap 'err "ERROR at $0 line ${BASH_LINENO[0]}. Exiting."; exit 1' ERR

info "Clean build objs and temporary files"
run ./scripts/clean-all.sh

info "Clean binaries and build products"
rm -rf ./ci/settings.yml
rm -rf ./config/autoVersion.c
rm -rf ./config/autoVersion.h
rm -rf ./config/settings.h
rm -rf ./config/settings.json
rm -rf ./reports
rm -rf ./*.bin
rm -rf ./*.elf
rm -rf ./*.exe


