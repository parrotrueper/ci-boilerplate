#!/usr/bin/env bash
# Exit on error
set -euo pipefail

# shellcheck source=/dev/null
. ci/functions.sh
# Error handling
trap 'printf "\n\nERROR at $0 line $LINENO. Exiting.\n\n"' ERR

# when we are on the pipeline, skip linting unless it's a PR or main branch
# build, to save time
should_lint(){
  on_pipeline=$(is_ci)
  linting="yes"
  if [[ "${on_pipeline}" = "yes" ]]; then
    if [[ -n "${BITBUCKET_PR_ID:-}" ]] || [[ "${BITBUCKET_BRANCH:-}" == "main" ]]; then
      # Linting enabled for PR or main branch builds
      linting="yes"
    else
      # Linting disabled for non-PR, non-main builds
      linting="no"
    fi
  fi
  echo "${linting}"
}
