#!/usr/bin/env bash
# Exit on error
set -euo pipefail

# shellcheck source=/dev/null
. ci/functions.sh
# Error handling
trap 'printf "\n\nERROR at $0 line $LINENO. Exiting.\n\n"' ERR

exe_list="./scripts/dotnet/exes_list.json"

version_data="./ci/version/version_vars.json"

on_pipeline=$(is_ci)
# get the git branch name
branch_name=$(git rev-parse --abbrev-ref HEAD)

platform="win"

usage() {
    cat <<Endofmessage

    Build DotNet Application

    Use: $0 [-h] -t <target> -c <linux|win>

    optional arguments:

        -h display this help and exit

    TARGET:

        -t select the DotNet target to build.
        -c select the platform to build for. Options are 'linux' or 'win'.
           Defaults to 'win' if not specified.

Endofmessage

    jq -r '.exes | keys[]' "${exe_list}" | while IFS= read -r key; do
        printf '            %s\n' "${key}"
    done

    cat <<Endofmessage


Endofmessage
}

parse_args() {
    if [[ $# -eq 0 ]]; then
        usage
        fatal 1 'Please specify a target'
    fi
    while [[ $# -gt 0 ]]; do
        case $1 in
            -t)
                shift
                if [[ $# -eq 0 ]]; then
                    fatal 1 'Missing argument for -t'
                fi
                target=$1
                shift
                ;;
            -c)
                shift
                platform=$1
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


get_build_number() {
    if [[ "${on_pipeline}" == "yes" ]]; then
        # bitbucket
        #build_number="${BITBUCKET_BUILD_NUMBER:?}"
        # jenkins
        #build_number="${BUILD_NUMBER:?}"
        # gitlab
        build_number="${CI_PIPELINE_IID:?}"
        #build_number=12345
    else
        info "Local dev, use a timestamp as build number"
        build_number=$(date --iso-8601=minutes)
        # remove '-',':', 'T' '+' and first two characters of the year to make it a 10 digit number
        build_number=$(echo "${build_number}" | sed 's/[-:]//g' | sed 's/T//g' | sed 's/+//g' | sed 's/^..//')
    fi
}

get_target_variables(){
    # find the version_variable for the target in exe_list.json file
    pipe_variable=$(jq -r .exes."${target}".version_variable "${exe_list}")
    suffix=$(jq -r .exes."${target}".version_suffix "${exe_list}")

    # get the value from version_vars.json using the version_variable
    version_value=$(jq -r ."${pipe_variable}" "${version_data}")
}

get_new_version_value(){
  if [[ "${on_pipeline}" == "yes" ]]; then
    if [[ "${branch_name}" == "main" ]]; then
      new_version_value="${version_value}.${build_number}_${suffix}"
    else
      suffix="FEATURE"
      new_version_value="FEATURE:${version_value}.${build_number}_${suffix}"
    fi
  else
      new_version_value="FLUX:${version_value}.${build_number}"
  fi
}

build_dotnet_target() {
    if [[ "${platform}" == "linux" ]]; then
        plat="linux-x64"
        output=$(jq -r .exes."${target}".linux_output "${exe_list}")
        binary="$(jq -r .exes."${target}".linux_binary "${exe_list}")"
    else
        plat="win-x64"
        output=$(jq -r .exes."${target}".win_output "${exe_list}")
        binary="$(jq -r .exes."${target}".win_binary "${exe_list}")"
    fi
    dotnet_dir=$(jq -r .exes."${target}".build_path "${exe_list}")
    dotnet_name=$(jq -r .exes."${target}".name "${exe_list}")
    header "Building DotNet target ${target} for platform ${platform}"
    cmd="dotnet publish ${dotnet_dir}/${dotnet_name} -p:InformationalVersion=${new_version_value} --runtime ${plat}"
    echo "Executing: ${cmd}"
    eval "${cmd}"
    header "Fetching artefact ${output} for DotNet target ${target} for platform ${platform}"
    mv "${binary}" "${output}"
    info "DotNet target ${target} built successfully. Output: ${output}"
    info "cleaning up build artifacts"
    cmd="dotnet clean ${dotnet_dir}/${dotnet_name} --runtime ${plat}"
    echo "Executing: ${cmd}"
    eval "${cmd}"
}

main() {
    parse_args "$@"
    get_build_number
    get_target_variables
    get_new_version_value
    echo "${new_version_value}"
    build_dotnet_target
}

main "$@"
