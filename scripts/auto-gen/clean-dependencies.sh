#!/usr/bin/env bash
# Exit on error
set -euo pipefail

# shellcheck source=/dev/null
. ci/functions.sh
# Error handling
trap 'printf "\n\nERROR at $0 line $LINENO. Exiting.\n\n"' ERR

#---------------------------------
info "Clean up auto-generated application sources"
run rm -rf ./ci/settings.yml
run rm -rf ./config/autoVersion.c
run rm -rf ./config/autoVersion.h
run rm -rf ./config/settings.h
run rm -rf ./config/settings.json

