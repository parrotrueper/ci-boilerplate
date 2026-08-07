#!/usr/bin/env bash
# Exit on error
set -euo pipefail

# get our absolute path
HERE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd -- "${HERE_DIR}/../.." && pwd)"

# Error handling
trap 'printf "\n\nERROR at $0 line $LINENO. Exiting.\n\n"' ERR

DEFAULT_EXCLUDE_FILE="${ROOT_DIR}/.codeguidelines"
EXCLUDE_FILE=""
echo "Default exclude list file: ${DEFAULT_EXCLUDE_FILE}"

fatal() {
    printf "[ERROR] %s\n" "$1" >&2
    exit 1
}

usage() {
    cat <<EOF
Usage:
    $0 (-root <dir> | -files <file1> [file2 ...]) [-exclude <list>] [-naughty_style|-naughty_developer]

Checks coding-guideline compliance via scripts/style/check_coding_guidelines.pl.

Examples:
  $0 -root modules/clock/src
  $0 -root . -exclude test,build,vendor
  $0 -files modules/clock/src/clockTick.c modules/clock/src/utcTime.c

Options:
  -root <dir>       Root directory to scan recursively
  -files <...>      One or more explicit files to check
  -exclude <list>   Comma-separated directory basenames to exclude
                    (default: test,build)
  -exclude-file <path>  Path to a .codeguidelines file to read exclude and ignore entries from
    -naughty_style | -naughty_developer  Warn loudly but do not fail on guideline violations
  -h, --help        Show this help
EOF
}

# comma-separated list of directory basenames to exclude (default: test,build)
EXCLUDE_LIST="test,build"
ROOT=""
FILES=()
MODE=""
naughty_style="false"
EXCLUDE_FILE=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        -root)
            shift
            [[ $# -gt 0 ]] || fatal "Missing value for -root"
            ROOT="$1"
            MODE="root"
            ;;
        -files)
            shift
            MODE="files"
            while [[ $# -gt 0 ]] && [[ "$1" != -* ]]; do
                FILES+=("$1")
                shift
            done
            continue
            ;;
        -exclude)
            shift
            [[ $# -gt 0 ]] || fatal "Missing value for -exclude"
            EXCLUDE_LIST="$1"
            ;;
        -exclude-file)
            shift
            [[ $# -gt 0 ]] || fatal "Missing value for -exclude-file"
            EXCLUDE_FILE="$1"
            ;;
        -naughty_style)
            naughty_style="true"
            ;;
        -naughty_developer)
            naughty_style="true"
            ;;
        -* )
            fatal "Unknown option: $1"
            ;;
        * )
            fatal "Unexpected positional argument: $1"
            ;;
    esac
    shift
done

if [[ "${MODE}" != "root" && "${MODE}" != "files" ]]; then
    fatal "Choose exactly one mode: -root or -files"
fi

if [[ "${MODE}" == "root" && ${#FILES[@]} -gt 0 ]]; then
    fatal "-root and -files cannot be used together"
fi

if [[ "${MODE}" == "files" && ${#FILES[@]} -eq 0 ]]; then
    fatal "-files requires at least one file"
fi

if [[ "${MODE}" == "root" && -z "${ROOT}" ]]; then
    fatal "-root requires a directory path"
fi

PERL_SCRIPT="${ROOT_DIR}/scripts/style/check_coding_guidelines.pl"
if command -v perl >/dev/null 2>&1 && [[ -f "${PERL_SCRIPT}" ]]; then
    run_perl_check() {
        local output=""
        RUN_PERL_RC=0

        set +e
        output=$(perl "${PERL_SCRIPT}" "$@" 2>&1)
        RUN_PERL_RC=$?
        set -e

        if (( RUN_PERL_RC != 0 )) && [[ -n "${output}" ]]; then
            printf "%s\n" "${output}" >&2
        fi

        return 0
    }

    if [[ "${MODE}" == "root" ]]; then
        set +e
        if [[ -n "${EXCLUDE_FILE}" ]]; then
            run_perl_check "${ROOT}" "--exclude-file=${EXCLUDE_FILE}"
        elif [[ -n "${EXCLUDE_LIST}" ]]; then
            run_perl_check "${ROOT}" "--exclude=${EXCLUDE_LIST}"
        elif [[ -f "${DEFAULT_EXCLUDE_FILE}" ]]; then
            run_perl_check "${ROOT}" "--exclude-file=${DEFAULT_EXCLUDE_FILE}"
        else
            run_perl_check "${ROOT}"
        fi
        rc=${RUN_PERL_RC}
        set -e
        if (( rc == 0 )); then
            exit 0
        fi

        if [[ "${naughty_style}" == "true" ]]; then
            # shellcheck disable=SC2059
            printf "\033[1;31m\n===============================================\n" >&2
            printf "!!! CODE STYLE DOES NOT COMPLY WITH GUIDELINES !!!\n" >&2
            printf "CODING GUIDELINES VIOLATIONS FOUND IN:  %s\n" "${ROOT}" >&2
            printf "BUILD WILL CONTINUE. PLEASE FIX THESE FILES.\n" >&2
            printf "===============================================\033[0m\n" >&2
            exit 0
        fi
        exit 1
    fi

    rc=0
    violation_count=0
    for file in "${FILES[@]}"; do
        if [[ ! -f "${file}" ]]; then
            echo "Missing file: ${file}" >&2
            rc=1
            continue
        fi

        set +e
        if [[ -n "${EXCLUDE_FILE}" ]]; then
            run_perl_check "${file}" "--exclude-file=${EXCLUDE_FILE}"
        elif [[ -f "${DEFAULT_EXCLUDE_FILE}" ]]; then
            run_perl_check "${file}" "--exclude-file=${DEFAULT_EXCLUDE_FILE}"
        else
            run_perl_check "${file}" "${EXCLUDE_LIST}"
        fi
        file_rc=${RUN_PERL_RC}
        set -e
        if (( file_rc != 0 )); then
            rc=1
            violation_count=$((violation_count + 1))
        fi
    done

    if (( rc != 0 )) && [[ "${naughty_style}" == "true" ]]; then
        # shellcheck disable=SC2059
        printf "\033[1;31m\n===============================================\n" >&2
        printf "!!! CODE STYLE DOES NOT COMPLY WITH GUIDELINES !!!\n" >&2
        printf "CODING GUIDELINES VIOLATIONS FOUND IN %d FILE(S).\n" "${violation_count}" >&2
        printf "BUILD WILL CONTINUE. PLEASE FIX THESE FILES.\n" >&2
        printf "===============================================\033[0m\n" >&2
        exit 0
    fi
    exit "${rc}"
fi

echo "Perl checker not found at ${PERL_SCRIPT}."
echo "Either install Perl or run the Perl checker directly."
exit 1
