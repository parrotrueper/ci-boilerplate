#!/usr/bin/env bash
# Exit on error
set -eEuo pipefail

# shellcheck source=/dev/null
. ci/functions.sh

trap 'err "ERROR at $0 line ${BASH_LINENO[0]}. Exiting."; exit 1' ERR

on_pipeline=$(is_ci)
is_docker=$(is_in_container)
container_cmd=()
debugging_cmd=()
target=""
jobs=12
fw_list="./scripts/firmware/fw_list.json"

usage() {
    cat <<Endofmessage

    Build firmware for a target

    Use: $0 [-h] [-d] [-j <jobs>] -t <target>

    optional arguments:

        -h display this help and exit

        -d don't clean up after build, use for debugging

        -j job count for Ninja builds

    TARGET:

        -t select the firmware to build, given a build code

Endofmessage

    jq -r '.firmwares | keys[]' "${fw_list}" | while IFS= read -r key; do
        printf '            %s\n' "${key}"
    done

    cat <<Endofmessage

            ALL,            builds all firmwares

Endofmessage
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -d)
                debugging_cmd=( -d )
                shift
                ;;
            -j)
                shift
                if [[ $# -eq 0 ]]; then
                    fatal 1 'Missing argument for -j'
                fi
                if [[ ! "$1" =~ ^[1-9][0-9]*$ ]]; then
                    fatal 1 "invalid job count: $1"
                fi
                jobs="$1"
                shift
                ;;
            -t)
                shift
                if [[ $# -eq 0 ]]; then
                    fatal 1 'Missing argument for -t'
                fi
                target=$1
                shift
                ;;
            -h)
                usage
                exit 0
                ;;
            -*|*)
                usage
                fatal 1 "Unknown option: $1"
                ;;
        esac
    done
}

check_dependencies() {
    if [[ ! -f ./ci/settings.yml ]] ||
       [[ ! -f ./config/settings.h ]] ; then
        run ./scripts/host/generate-dependencies.sh
    fi
}

func_build_fw() {
    if [[ "${is_docker}" = "yes" ]] || [[ "${on_pipeline}" == "yes" ]]; then
        # shellcheck source=/dev/null
        source /etc/bash.bashrc
        info 'Already in container or pipeline'
    else
        info 'On Host ...'
        container_cmd=( ./scripts/run-script-in-pipe.sh )
    fi

    run "${container_cmd[@]}" ./scripts/firmware/elves.sh "${debugging_cmd[@]}" -j "${jobs}" -t "${target}"
}

main() {
    parse_args "$@"

    if [[ "${on_pipeline}" == "yes" ]]; then
        info 'Running in a pipeline'
        info 'Patching linter license for pipeline'
        run cp ./dev-docker/pclp-subscription.lic /opt/pclp/
    else
        info 'Running local'
        check_dependencies
    fi

    if [[ -z ${target} ]]; then
        usage
        fatal 1 'Please specify a target'
    fi

    func_build_fw
}

main "$@"
