#!/usr/bin/env bash
# shellcheck disable=SC2312
# Exit on error
set -eEuo pipefail

# shellcheck source=/dev/null
. ci/functions.sh

# Error handling
trap 'err "ERROR at $0 line ${BASH_LINENO[0]}. Exiting."; exit 1' ERR

# shellcheck source=/dev/null
cfg_file="./config.json"

net_flavour="net_default"
settings_file="./ci/settings.yml"

parse_args() {
	# input argument is the name of the network settings we should use from the
	# configuration file. Can be "net_alternate" or "net_default". If none then
	# default is used.

	# if no arguments supplied then set it to default
	if [[ $# -ne 0 ]]; then
		net_flavour=$1
	fi

	if [[ ${net_flavour} = "net_alternate" ]]; then
		info "Generating altenate network settings for Python sources"
	else
		info "Generating default network settings for Python sources"
		net_flavour="net_default"
	fi
}


create_usr_file() {
cat > "${settings_file}" << EOF
# Automatically generated file do not modify

settings:

    broker_ip: "$(jq -r ".${net_flavour}.broker" "${cfg_file}")"
    mqtt_port: $(jq -r ".${net_flavour}.port" "${cfg_file}")


EOF
}

# script starts here
#===================
main(){
	info "Application settings"
    parse_args "$@"
	create_usr_file
}

main "$@"
