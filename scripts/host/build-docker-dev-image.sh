#!/usr/bin/env bash
# Exit on error
set -eEuo pipefail

# shellcheck source=/dev/null
. ci/functions.sh

# Error handling
trap 'err "ERROR at $0 line ${BASH_LINENO[0]}. Exiting."; exit 1' ERR

# default argument values
#------------------------
use_cache="yes"
verbose="no"

# Help function
#--------------
# shellcheck disable=SC2317  # Don't warn about unreachable commands in this function
usage(){
   cat <<Endofmessage

    Build the development docker image used for devcontainer.

    Use: $0  [-h] [-c] [-v]

    optional arguments:

        -h display this help and exit

        -c do a clean build, i.e. do not use cache, will take longer

        -v verbose build

Endofmessage
}

# parse input arguments
#----------------------
ParseArgs(){
    while [[ $# -gt 0 ]]; do
        arg="$1"
        case ${arg} in
            -c) use_cache="no" ; shift ;;
            -v) verbose="yes"   ; shift ;;
            -h) usage ; exit 0  ; ;;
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

BuildDockerImage(){
	# shellcheck source=/dev/null
	. .env

    bld_cmd="docker build"

    if [[ "${verbose}" == "yes" ]]; then
        bld_cmd+=" --progress=plain"
    fi

    if [[ "${use_cache}" == "no" ]]; then
        bld_cmd+=" --no-cache"
    fi
    bld_cmd+=" -f ${DKR_FW_FILE:?}"
    bld_cmd+=" -t ${DKR_FW_IMAGE_NAME:?}"
	bld_cmd+=" ${DKR_FW_BLD_CONTEXT:?}"

	info "${bld_cmd}"
    run eval "${bld_cmd}"

}

# script starts here
#===================
main(){
    bail_if_in_container "$0"
    ParseArgs "$@"
    BuildDockerImage
}

main "$@"

