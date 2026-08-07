#!/usr/bin/env bash
# Convert CRLF line endings to LF.
# Usage:
#   fix-line-endings.sh [--dry-run] [--verbose] [PATH ...]
#
# If no PATH is provided, the current directory is scanned recursively.

set -euo pipefail

dry_run=0
verbose=0
targets=()

usage() {
    echo "Usage: ${0} [--dry-run] [--verbose] [PATH ...]"
    echo "Converts CRLF line endings to LF in files under PATH (file or directory)."
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -n|--dry-run)
            dry_run=1
            shift
            ;;
        -v|--verbose)
            verbose=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        --)
            shift
            while [[ $# -gt 0 ]]; do
                targets+=("$1")
                shift
            done
            ;;
        -*)
            echo "Error: Unknown option '$1'"
            usage
            exit 1
            ;;
        *)
            targets+=("$1")
            shift
            ;;
    esac
done

if [[ ${#targets[@]} -eq 0 ]]; then
    targets=(".")
fi

checked_count=0
fixed_count=0

process_file() {
    local file="$1"

    # Skip binary files.
    if ! grep -Iq . "${file}"; then
        return
    fi

    checked_count=$((checked_count + 1))

    if grep -q $'\r$' "${file}"; then
        if [[ ${dry_run} -eq 1 ]]; then
            echo "Would fix: ${file}"
        else
            sed -i 's/\r$//' "${file}"
            echo "Fixed: ${file}"
        fi
        fixed_count=$((fixed_count + 1))
    elif [[ ${verbose} -eq 1 ]]; then
        echo "Unchanged: ${file}"
    fi
}

for target in "${targets[@]}"; do
    if [[ ! -e "${target}" ]]; then
        echo "Warning: Path not found: ${target}"
        continue
    fi

    if [[ -f "${target}" ]]; then
        process_file "${target}"
        continue
    fi

    if [[ -d "${target}" ]]; then
        while IFS= read -r -d '' file; do
            process_file "${file}"
        done < <(find "${target}" -type f -not -path '*/.git/*' -print0 || true)
        continue
    fi

    echo "Warning: Unsupported path type, skipping: ${target}"
done

if [[ ${dry_run} -eq 1 ]]; then
    echo "Dry-run complete. Checked ${checked_count} text file(s), would fix ${fixed_count} file(s)."
else
    echo "Done. Checked ${checked_count} text file(s), fixed ${fixed_count} file(s)."
fi
