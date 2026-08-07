#!/usr/bin/env bash
# Exit on error
set -eEuo pipefail

# shellcheck source=/dev/null
. ci/functions.sh

# Error handling
trap 'err "ERROR at $0 line ${BASH_LINENO[0]}. Exiting."; exit 1' ERR

cfg_file="None"
is_docker=$(is_in_container)

# Help function
#--------------
# shellcheck disable=SC2317  # Don't warn about unreachable commands in this function
usage() {
	cat <<Endofmessage

    Generate Doxygen documentaion

    Use: $0  [-h] [-c <configuration file>] [-d]

    optional arguments:

        -h display this help and exit

        -c path and filename of the configuration file

	Example: $0 -c ./foo_app/.doxy-cfg

Endofmessage
}

# parse input arguments
#----------------------
ParseArgs() {
	while [[ $# -gt 0 ]]; do
		arg="$1"
		case ${arg} in
		-c) cfg_file=$2
			shift 2
			;;
		-h) usage
			exit 0
			;;
		-*) usage
			echo "unknown ${arg}"
			exit 1
			;;
		*)  usage
			echo "unknown ${arg}"
			exit 1
			;;
		esac
	done
}

# script starts here
#===================
main(){

    ParseArgs "$@"

	# if the target is none display help and bail
	if [[ "${cfg_file}" = "None" ]]; then
		usage
		fatal 1 "Please specify a configuration file"
	fi
    # Run Doxygen
	container=""
	on_pipeline=$(is_ci)

	if [[ "${is_docker}" = "yes" ]]; then
		# shellcheck source=/dev/null
		source /etc/bash.bashrc
        info "Already in container ..."
    elif [[ "${on_pipeline}" = "yes" ]]; then
		# shellcheck source=/dev/null
		source /etc/bash.bashrc
    else
        info "On Host ..."
		container="./scripts/run-script-in-pipe.sh"
	fi

	# get the value of the output directory from the configuration file
	output_dir=$(command grep "^OUTPUT_DIRECTORY" "${cfg_file}" | command sed 's/.*= *//')
	run mkdir -p "${output_dir}"

	"${container}" "doxygen ${cfg_file}"

}

main "$@"

