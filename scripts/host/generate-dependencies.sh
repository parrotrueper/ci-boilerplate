#!/usr/bin/env bash
# shellcheck disable=SC2312
# Exit on error
set -euo pipefail

# shellcheck source=/dev/null
. ci/functions.sh
# Error handling
trap 'printf "\n\nERROR at $0 line $LINENO. Exiting.\n\n"' ERR

cfg_file="./config.json"

info "Checking branch name"
if [[ $(is_ci) = "yes" ]]; then
	current_branch="${BITBUCKET_BRANCH:?}"
else
	current_branch="$(git rev-parse --abbrev-ref HEAD)"
fi

info "Building branch ${current_branch}"

info "Checking for $(jq -r .net_alternate.branch "${cfg_file}") branch"

net_flavour=""
if [[ ${current_branch} = "$(jq -r ".net_alternate.branch" "${cfg_file}")" ]]; then
	info "Alternate network branch match"
	net_flavour="net_alternate"
else
	info "Default network branch"
	net_flavour="net_default"
fi

#---------------------------------
info "Clean up"
run ./scripts/auto-gen/clean-dependencies.sh
#---------------------------------

header "Generating Depenendencies"

separator "Generate C/C++ settings file"
run ./scripts/auto-gen/generate-c-settings.sh "${net_flavour}"

separator "Generate python settings file"
run ./scripts/auto-gen/generate-py-settings.sh "${net_flavour}"

separator "Generate C# settings file"
run ./scripts/auto-gen/generate-csharp-settings.sh "${net_flavour}"

separator "Generate version files"
run ./scripts/auto-gen/generate-version-files.sh "${net_flavour}"

separator "Update version numbers"
run ./ci/version/increment-versions.sh

#run cat ./ci/settings.yml
#run cat ./config/settings.h
