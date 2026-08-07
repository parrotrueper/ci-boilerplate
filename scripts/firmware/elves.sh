#!/usr/bin/env bash
# Exit on error
set -eEuo pipefail

# shellcheck source=/dev/null
. ci/functions.sh

trap 'printf "\n\nERROR at $0 line $LINENO. Exiting.\n\n"' ERR

on_pipeline=$(is_ci)
is_docker=$(is_in_container)
report_dir="./reports"
build_all="no"
debugging="no"
target=""
jobs=1
fw_list="./scripts/firmware/fw_list.json"

parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -d)
                debugging="yes"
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
                have_key="$(jq --arg key "$1" '.firmwares | has($key)' "${fw_list}")"
                if [[ "${have_key}" == true ]]; then
                    target=$1
                else
                    case $1 in
                        ALL)
                            build_all="yes"
                            ;;
                        *)
                            fatal 1 "unknown -t value: $1"
                            ;;
                    esac
                fi
                shift
                ;;
            -*|*)
                fatal 1 "Unknown option: $1"
                ;;
        esac
    done
}

check_dependencies() {
    if [[ "${on_pipeline}" == "no" ]]; then
        if [[ ! -f ./ci/settings.yml ]] ||
           [[ ! -f ./config/settings.h ]] ; then
            run ./scripts/host/generate-dependencies.sh
        fi
    fi
}

build_elf() {
    local target_key="$1"
    local cmakelist_dir="$2"
    local build_type="$3"
    local elf_name="$4"
    local compiler_path
    local here_dir
    local build_dir
    local fw_report_dir


    if [[ "${debugging}" == "yes" ]]; then
        header 'DEBUG build enabled -- build directory will not be removed after build'
    fi

    compiler_path="$(jq -r '.toolchain.compiler_path' "${fw_list}")"

    here_dir="$(realpath ./)"
    build_dir="$(realpath "./${cmakelist_dir}/build_${target_key}_${build_type}")"
    fw_report_dir="${here_dir}/reports/${build_type}"

    run rm -rf "${build_dir}"
    run mkdir -p "${build_dir}"
    run mkdir -p "${fw_report_dir}"

    info "Generating version file for ${target_key}"
    run ./scripts/firmware/create-fw-ver-file.sh -t "${target_key}"
    header "${build_type}"

    export PATH="${PATH}:${compiler_path}"
    run cd "${build_dir}"
    cmake -G Ninja -DCMAKE_BUILD_TYPE="${build_type}" ../
    ninja -j "${jobs}" -k 1
    if [[ "${debugging}" == "no" ]]; then
        ninja lint
    fi
    run cd "${here_dir}"

    run cp "${build_dir}/${elf_name}.elf" "${here_dir}/${elf_name}.elf"
    run "${compiler_path}/arm-none-eabi-objcopy" -O binary \
        "${here_dir}/${elf_name}.elf" "${here_dir}/${elf_name}.bin"

    if [[ "${debugging}" == "no" ]]; then
        run rm -rf "${build_dir}"
    fi
}

build_targets() {
    local key
    local fw_path
    local build_type
    local elf_name

    if [[ "${build_all}" == "yes" ]]; then
        jq -r '.firmwares | keys[]' "${fw_list}" | while IFS= read -r key; do
            info "${key}"
            fw_path="$(jq -r ".firmwares[\"${key}\"].path" "${fw_list}")"
            build_type="$(jq -r ".firmwares[\"${key}\"].cmake_build_type" "${fw_list}")"
            elf_name="$(jq -r ".firmwares[\"${key}\"].cmake_elf_name" "${fw_list}")"
            run build_elf "${key}" "${fw_path}" "${build_type}" "${elf_name}"
        done
    else
        if [[ -z ${target} ]]; then
            fatal 1 'Please specify a target'
        fi
        info "${target}"
        fw_path="$(jq -r ".firmwares.${target}.path" "${fw_list}")"
        build_type="$(jq -r ".firmwares.${target}.cmake_build_type" "${fw_list}")"
        elf_name="$(jq -r ".firmwares.${target}.cmake_elf_name" "${fw_list}")"
        run build_elf "${target}" "${fw_path}" "${build_type}" "${elf_name}"
    fi
}

main() {
    on_pipeline=$(is_ci)
    if [[ "${on_pipeline}" == "yes" ]] || [[ "${is_docker}" = "yes" ]]; then
        parse_args "$@"
        run mkdir -p "${report_dir}"
        check_dependencies
        build_targets
    else
        err 'Do not invoke this script directly!'
        warn 'use ./scripts/build_fw.sh'
        fatal 1 'Aborting...'
    fi
}

main "$@"
