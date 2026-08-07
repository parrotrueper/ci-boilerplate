#!/usr/bin/env bash
# Exit on error
set -eEuo pipefail

# shellcheck source=/dev/null
. ci/functions.sh

trap 'err "ERROR at $0 line ${BASH_LINENO[0]}. Exiting."; exit 1' ERR

version_to_check=""
binary_file=""

usage() {
    cat <<Endofmessage

    Check the binary version of the MCU firmware

    Use: $0 -v <version number to check> -f <binary file to check>

    optional arguments:

        -h display this help and exit

    VERSION:

        -v version number to check

        -f path to the firmware binary (.bin) to check against

    Example:

        $0 -v 1.22.2_PROD -f ./build/firmware.bin
Endofmessage
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h)
                usage
                exit 0
                ;;
            -v)
                shift
                if [[ $# -eq 0 ]]; then
                    usage
                    fatal 2 "Error: missing version number after -v" >&2
                fi
                version_to_check="$1"
                ;;
            -f)
                shift
                if [[ $# -eq 0 ]]; then
                    usage
                    fatal 2 "Error: missing binary file path after -f" >&2
                fi
                binary_file="$1"
                ;;
            *)
                usage
                fatal 2 "Error: unknown option $1" >&2
                ;;
        esac
        shift
    done
}

check_input(){
   if [[ -z "${version_to_check:-}" || -z "${binary_file:-}" ]]; then
       usage
       fatal 2 "Error: both -v and -f are required" >&2
   fi
   if [[ ! -f "${binary_file}" ]]; then
       usage
       fatal 1 "Error: firmware file '${binary_file}' does not exist" >&2
   fi
}
check_version() {
   info "Checking binary version '${version_to_check}' against firmware file '${binary_file}'..."

   run strings -n 4 -a "${binary_file}" | grep -q "${version_to_check}" || {
       fatal 1 "Error: version '${version_to_check}' not found in binary file '${binary_file}'" >&2
   }
   info "Version '${version_to_check}' found in binary file '${binary_file}'."
}

main() {
    info "parsing arguments"
    parse_args "$@"
    info "checking input"
    check_input
    info "checking version"
    check_version
}

main "$@"
