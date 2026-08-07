#!/usr/bin/env bash
# Exit on error
set -euo pipefail

# Error handling
trap 'printf "\n\nERROR at $0 line $LINENO. Exiting.\n\n"' ERR

# shellcheck source=/dev/null
. ci/functions.sh

# Usage: ./scripts/generate_coding_guidelines_report.sh [path]
# Runs the Perl checker, saves raw output to reports/, and prints a colorized view.

ROOT="${1:-.}"
REPORT_DIR="./reports/coding_guidelines"
RAW="${REPORT_DIR}/report_raw.txt"

mkdir -p "${REPORT_DIR}"

perl scripts/style/check_coding_guidelines.pl "${ROOT}" >"${RAW}" 2>&1 || RC=$?
RC=${RC:-0}

if [[ -s "${RAW}" ]]; then
    # If the Perl checker already emitted ANSI escapes, just print raw to avoid
    # double-encoding; otherwise apply sed-based coloring for plain output.
    if grep -q $'\e' "${RAW}"; then
        cat "${RAW}"
    else
        sed -E \
            -e "s/^(ENUM_MEMBER_STYLE:)/\x1b[33m\1\x1b[0m/" \
            -e "s/^(LONG_IDENTIFIER:)/\x1b[31m\1\x1b[0m/" \
            -e "s/^(TYPEDEF_NAMING:)/\x1b[36m\1\x1b[0m/" \
            -e "s/^(FILENAME_TOO_LONG:)/\x1b[35m\1\x1b[0m/" \
            -e "s/^(FILENAME_STYLE:)/\x1b[34m\1\x1b[0m/" \
            -e "s/^(.*:)/\x1b[37m\1\x1b[0m/" "${RAW}"
    fi
    info "Raw report saved to: ${RAW}"
else
    info "No violations found. Raw report saved to: ${RAW}"
fi

exit "${RC}"
