#!/usr/bin/env bash
# shellcheck disable=SC2312
# Exit on error
set -eEuo pipefail

# shellcheck source=/dev/null
. ci/functions.sh

# Error handling
trap 'err "ERROR at $0 line ${BASH_LINENO[0]}. Exiting."; exit 1' ERR

# This script is called by scripts/generate-dependencies

# shellcheck source=/dev/null
cfg_file="./config.json"

net_flavour="net_default"
settings_file="./config/settings.h"

parse_args() {
	# input argument is the name of the network settings we should use from the
	# configuration file. Can be "net_alternate" or "net_default". If none then
	# default is used.

	# if no arguments supplied then set it to default
	if [[ $# -ne 0 ]]; then
		net_flavour=$1
	fi

	if [[ ${net_flavour} = "net_alternate" ]]; then
		info "Generating altenate network settings for C/C++ sources"
	else
		info "Generating default network settings for C/C++ sources"
		net_flavour="net_default"
	fi
}

# Function to split IP into octets
split_ip() {
	IFS='.' read -r o0 o1 o2 o3 <<<"$1"
	echo "${o0} ${o1} ${o2} ${o3}"
}

get_net_values() {
	# Extract values from config.json using jq
	broker=$(jq -r ".${net_flavour}.broker" "${cfg_file}")
	port=$(jq -r ".${net_flavour}.port" "${cfg_file}")
	device=$(jq -r ".${net_flavour}.device" "${cfg_file}")

	# Split IPs into octets
	read -r b0 b1 b2 b3 <<<"$(split_ip "${broker}")"
	read -r d0 d1 d2 d3 <<<"$(split_ip "${device}")"

}

# Generate settings.h
create_file() {
	get_net_values

	cat >"${settings_file}" <<EOF
/* clang-format off */
/**
 * \file settings.h
 * \brief Automatically generated file do not modify
 */
#ifndef SETTINGS_H__
#define SETTINGS_H__

#ifdef __cplusplus
  extern "C"
  {
#endif /*__cplusplus */


#include "targetOs.h"

#if OS_THREADX

	/* Subnet ${b0}.${b1}.${b2}.XXX  */

	/* MQTT Broker */
	#define SETTINGS_IP                 "${broker}"
	#define SETTINGS_OCTET_0            ((ULONG)(${b0}))
	#define SETTINGS_OCTET_1            ((ULONG)(${b1}))
	#define SETTINGS_OCTET_2            ((ULONG)(${b2}))
	#define SETTINGS_OCTET_3            ((ULONG)(${b3}))
	#define SETTINGS_IPV4               IP_ADDRESS(${b0},${b1},${b2},${b3})
	#define SETTINGS_PORT               (${port})

	/* Our own IP as an MQTT Client */
	#define SETTINGS_API_NET_IP         IP_ADDRESS(${d0},${d1},${d2},${d3})

#endif /*OS_THREADX */

#ifdef __cplusplus
  }
#endif /*__cplusplus */

#endif /* SETTINGS_H__ */
/* clang-format on */
EOF
}

# script starts here
#===================
function main(){
	# These are the settings for all end firmwares
	info "Application settings"
    parse_args "$@"
	create_file
}

main "$@"
