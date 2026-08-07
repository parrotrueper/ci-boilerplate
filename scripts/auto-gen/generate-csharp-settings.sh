#!/usr/bin/env bash
# Exit on error
set -eEuo pipefail

# shellcheck source=/dev/null
. ci/functions.sh

# Error handling
trap 'err "ERROR at $0 line ${BASH_LINENO[0]}. Exiting."; exit 1' ERR


# shellcheck source=/dev/null
cfg_file="./config.json"

net_flavour="net_default"
settings_file="./config/settings.h"

# if no arguments supplied then set it to default
if [[ $# -eq 0 ]]; then
	net_flavour="net_default"
else
	net_flavour=$1
fi


if [[ ${net_flavour} = "net_alternate" ]]; then
	info "Generating altenate network settings for C# sources"
else
	info "Generating default network settings for C# sources"
	net_flavour="net_default"
fi


settings_file="./config/settings.json"

# Generate settings.json using jq
jq ".${net_flavour} | {
  Settings: {
    BrokerIp: (.broker // null),
    BrokerPort: (.port // null),
  }
}" "${cfg_file}" > "${settings_file}"
