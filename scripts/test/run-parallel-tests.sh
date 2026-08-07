#!/usr/bin/env bash
# Exit on error
set -eEuo pipefail

# shellcheck source=/dev/null
. ci/functions.sh
# shellcheck source=/dev/null
source ./scripts/test/should-lint.sh

# Error handling
trap 'err "ERROR at $0 line ${BASH_LINENO[0]}. Exiting."; exit 1' ERR


# shellcheck source=/dev/null
source ./scripts/test/.testenv
# environment variables for gtest
export GTEST_COLOR
export GTEST_OUTPUT_ON_FAILURE
export GTEST_OUTPUT
export GTEST_BREAK_ON_FAILURE

# directory locations
#--------------------
report_dir="./reports"

build_all="yes"
debugging="no"
test_list=./scripts/test/tests.json
target=""
jobs=1
linting=$(should_lint)
is_docker=$(is_in_container)


# parse input arguments
#----------------------
ParseArgs(){
    local arg

    while [[ $# -gt 0 ]]; do
        arg="$1"
        case ${arg} in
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
                build_all="no"
                have_key="$(jq --arg key "$1" '.parallel | has($key)' "${test_list}")"
                if [[ "true" = "${have_key}" ]]; then
                    target="$1"
                else
                    case $1 in
                        ALL|ALL-parallel)
                            build_all="yes"
                            ;;
                        *)
                            fatal 1 "unknown ${arg}"
                            ;;
                    esac
                fi
                shift
                ;;
            -* )
                fatal 1 "unknown ${arg}"
                ;;
            *)
                fatal 1 "unknown ${arg}"
                ;;
        esac
    done
}

RunTest(){
    local tst_path="$1"
    local build_type="$2"
    local skip_test="$3"
    local build_config="$4"

    local do_lint="no"

    if [[ "${tst_path}" = "null" ]] || [[ "${build_type}" = "null" ]] || [[ "${skip_test}" = "null" ]]; then
        fatal 1 "path=${tst_path}, build=${build_type}, skip=${skip_test}"
    fi

    if [[ "${debugging}" = "no" ]] && [[ "${build_type}" = "Quick" ]] && [[ "${linting}" = "yes" ]]; then
        do_lint="yes"
        info "Linting enabled for ${tst_path} [${build_type}]"
    fi

    if [[ "${build_all}" == "yes" ]]; then
        skip_test="no"
    fi
    if [[ ${skip_test} = "no" ]]; then
        local here_dir
        local build_dir

        here_dir=$(realpath ./)
        build_dir=$(realpath "./${tst_path}/build")

        header "${build_type}"

        if [[ "${debugging}" = "no" ]]; then
            run rm -rf "${build_dir}"
        fi
        run mkdir -p "${build_dir}"
        run cd "${build_dir}"
            make_cmd="cmake -G Ninja -DCMAKE_C_COMPILER=${cc_ver:?}"
            if [[ "${build_config}" != "null" ]]; then
                make_cmd+=" -DCMAKE_BUILD_CONFIG=${build_config}"
            fi
            make_cmd+=" -DCMAKE_CXX_COMPILER=${cppc_ver:?}"
            make_cmd+=" -DCMAKE_BUILD_TYPE=${build_type} ../"
            eval "${make_cmd}"
            # run the tests first
            ninja -j "${jobs}"
            # then lint
            if [[ "${do_lint}" = "yes" ]]; then
                ninja -j "${jobs}" lint
            fi
        run cd "${here_dir}"
        if [[ "${debugging}" = "no" ]]; then
            run rm -rf "${build_dir}"
        fi
    else
        if [[ "${build_all}" == "yes" ]]; then
            warn "TEST DID NOT RUN [${build_type}]"
        fi
    fi

}

RunOffTargetTests(){

  if [[ ${build_all} = "yes" ]]; then
	for key in $(jq -r '.parallel | keys[]' "${test_list}"); do
    	value=$(jq -r ".parallel[\"${key}\"]" "${test_list}")
    	info "${key}: ${value}"
		test_path="$(jq -r ".parallel.${key}.path" "${test_list}")"
        run_type="$(jq -r ".parallel.${key}.run" "${test_list}")"
		skip="$(jq -r ".parallel.${key}.skip" "${test_list}")"
		build_config="$(jq -r ".parallel.${key}.build_config" "${test_list}")"

		run RunTest "${test_path}" "${run_type}" "${skip}" "${build_config}"
	done

  else
	info "${target}"
	test_path="$(jq -r ".parallel.${target}.path" "${test_list}")"
    run_type="$(jq -r ".parallel.${target}.run" "${test_list}")"
	skip="$(jq -r ".parallel.${target}.skip" "${test_list}")"
	build_config="$(jq -r ".parallel.${target}.build_config" "${test_list}")"

	run RunTest "${test_path}" "${run_type}" "${skip}" "${build_config}"
  fi

}

# script starts here
#===================
main(){
    on_pipeline=$(is_ci)
    if [[ "${on_pipeline}" = "yes" ]] || [[ "${is_docker}" = "yes" ]]; then
        ParseArgs "$@"
        mkdir -p "${report_dir}"
        RunOffTargetTests
    else
        err "Do not invoke this script directly!"
        warn "use ./scripts/run-tests.sh"
        fatal 1 "Aborting..."
    fi
}

main "$@"
