#!/usr/bin/env bash
# Exit on error
set -eEuo pipefail

# shellcheck source=/dev/null
source ci/functions.sh
# Error handling
trap 'printf "\n\nERROR at $0 line $LINENO. Exiting.\n\n"' ERR

# This script is invoked by
# ./ci/test

is_docker=$(is_in_container)

initialise() {
    header "Initialising Firmware Pipeline Run"
    # shellcheck source=/dev/null
    source /etc/bash.bashrc
    run ./scripts/purge.sh
    run clear
    info "Local pipeline test run"
    info "Toolchain for the pipeline"
    gcc --version
    clang-format --version
    #info $PATH
    fw_list="./scripts/firmware/fw_list.json"

    stm32programmer="$(jq -r ".toolchain.programmer" "${fw_list}")"
    ${stm32programmer} --version

    header "Clang Format Fix"
    run ./scripts/do-clang-format.sh
}

generate_deps_lint() {
    # as per the first step in the pipeline.
    header "Generate Dependencies & Linters"
    info "Generating dependencies"
    run ./scripts/host/generate-dependencies.sh

    info "Development Environment checks and Shell Linting"
    run ./ci/run-shell-linter.sh
}

get_job_count() {
    nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1
}
# benchmarking shows that the sweetspot for parallel jobs is around 12
set_job_count() {
    local im_debugging="no"
    local max_jobs=1

    max_jobs="$(get_job_count)"
    if [[ "${im_debugging}" = "yes" ]]; then
        echo "Using ${max_jobs} parallel jobs for ALL-serial tests"
        exit 0
    fi
    # check if we can support 12 jobs, if not use 2 less than the max to
    # avoid overloading the system
    used_jobs=12
    if [[ "${max_jobs}" -lt 12 ]]; then
        used_jobs=$((max_jobs - 2))
        if [[ "${used_jobs}" -lt 1 ]]; then
            used_jobs=1
        fi
    fi
    echo "${used_jobs}"
}

build_all_firmwares_parallel() {
    local job_limit fw_list targets

    job_limit="$1"
    fw_list="./scripts/firmware/fw_list.json"

    if ! command -v jq >/dev/null 2>&1; then
        fatal 1 'jq is required to enumerate firmware targets'
    fi

    targets=$(jq -r '.firmwares | keys[]' "${fw_list}")

    if command -v parallel >/dev/null 2>&1; then
        header "Parallel firmware builds"
        info "Building all firmwares in parallel with up to ${job_limit} concurrent targets"
        printf '%s\n' "${targets}" | parallel --lb --tag -j "${job_limit}" --halt now,fail=1 ./scripts/build-fw.sh -t {} -j 1
    else
        header "Serial firmware builds"
        info "GNU parallel not installed; building one firmware at a time"
        for target in ${targets}; do
            run ./scripts/build-fw.sh -t "${target}" -j 2
        done
    fi
}

parallel_with_failure_summary() {
    local job_limit=$1
    shift
    local result_dir jobdir exit_code

    result_dir=$(mktemp -d)
    if ! parallel --lb --tag --results "${result_dir}" -j "${job_limit}" --halt now,fail=1 ::: "$@"; then
        err "Parallel stage failed; displaying failed job output"
        for jobdir in "${result_dir}"/*/*; do
            if [[ -f "${jobdir}/exit" ]]; then
                exit_code=$(< "${jobdir}/exit")
                if [[ "${exit_code}" -ne 0 ]]; then
                    local job_command job_stdout job_stderr
                    printf '\n===== PARALLEL JOB FAILED =====\n'
                    if [[ -f "${jobdir}/command" ]]; then
                        job_command=$(<"${jobdir}/command")
                    else
                        job_command=''
                    fi
                    printf 'Command: %s\n' "${job_command}"
                    printf 'Exit code: %s\n' "${exit_code}"
                    if [[ -s "${jobdir}/stdout" ]]; then
                        job_stdout=$(<"${jobdir}/stdout")
                        printf 'Stdout:\n%s\n' "${job_stdout}"
                    fi
                    if [[ -s "${jobdir}/stderr" ]]; then
                        job_stderr=$(<"${jobdir}/stderr")
                        printf 'Stderr:\n%s\n' "${job_stderr}"
                    fi
                fi
            fi
        done
        rm -rf "${result_dir}"
        return 1
    fi
    rm -rf "${result_dir}"
}

run_local_parallel_stages() {
    local max_jobs sweetspot parallel_slots stage_jobs

    max_jobs="$(get_job_count)"
    sweetspot=12

    if [[ "${max_jobs}" -ge 30 ]]; then
        parallel_slots=3
    elif [[ "${max_jobs}" -ge 20 ]]; then
        parallel_slots=2
    else
        parallel_slots=1
    fi

    stage_jobs=$((max_jobs / parallel_slots))
    if [[ "${stage_jobs}" -gt ${sweetspot} ]]; then
        stage_jobs=${sweetspot}
    fi

    if command -v parallel >/dev/null 2>&1; then
        export -f build_all_firmwares_parallel
        header "Parallel local build/test stages"
        info "Running up to ${parallel_slots} stages in parallel with ${stage_jobs} jobs each"
        parallel_with_failure_summary "${parallel_slots}" \
            "./scripts/run-tests.sh -t an_app_with_gtest_parallel -j ${stage_jobs}" \
            "./scripts/run-tests.sh -t another_app_with_gtest_parallel -j ${stage_jobs}" \
            "bash -lc 'build_all_firmwares_parallel ${stage_jobs}'"
    else
        run ./scripts/run-tests.sh -t an_app_with_gtest_parallel -j "${stage_jobs}"
        run ./scripts/run-tests.sh -t another_app_with_gtest_parallel -j "${stage_jobs}"
        build_all_firmwares_parallel "${stage_jobs}"
    fi
}


# script starts here
#===================
main() {
    on_pipeline=$(is_ci)
    if [[ "${on_pipeline}" = "yes" ]] || [[ "${is_docker}" = "yes" ]]; then
        local start_time end_time elapsed
        start_time=$(date +%s.%N)

        initialise

        generate_deps_lint

        header "Run Off-Target Tests"
        used_jobs=$(set_job_count)
        ./scripts/run-tests.sh -t ALL-serial -j "${used_jobs}"

        header "Building All Firmwares"
        run_local_parallel_stages

        header "FOO GUI"
        # bash script works, now try the powershell
        ./scripts/dotnet/build-exes.ps1 -t foo_gui -c win
        ./scripts/dotnet/build-exes.ps1 -t foo_gui -c linux
        header "BAR GUI"
        ./scripts/dotnet/build-exes.ps1 -t bar_gui -c win
        ./scripts/dotnet/build-exes.ps1 -t bar_gui -c linux

        header "~~~~~~~~~~~~~~~~~~~ BUILD STAGE DONE ~~~~~~~~~~~~~~~~~~~~~~~"
        end_time=$(date +%s.%N)
        elapsed=$(awk "BEGIN { print ${end_time} - ${start_time} }")

        # here you could add a stage to push artefacts to a remote server

        header "~~~~~~~~~~~~~~~~~~~ DONE ~~~~~~~~~~~~~~~~~~~~~~~"

        printf 'pipeline completed in %.3f seconds\n' "${elapsed}"
        header "Cleanup"
        run ./scripts/purge.sh
        header "Changes left to commit"
        run git status
    else
        err "Do not invoke this script directly!"
        warn "use ./ci/test"
        fatal 1 "Aborting..."
    fi
}

main "$@"
