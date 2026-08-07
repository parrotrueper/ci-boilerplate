#!/usr/bin/env bash
# Insert header guard boilerplate into a .h file
# Usage: insert-header-guard.sh <filepath>

set -e

filepath="$1"

if [[ -z "${filepath}" ]]; then
    echo "Usage: $0 <filepath>"
    exit 1
fi

if [[ ! -f "${filepath}" ]]; then
    echo "Error: File '${filepath}' does not exist"
    exit 1
fi

basename=$(basename "${filepath}" .h)
guard=$(echo "${basename}" | tr '[:lower:]' '[:upper:]')_H__

cat > "${filepath}" << EOF
#ifndef ${guard}
#define ${guard}
#ifdef __cplusplus
extern "C" {
#endif /* __cplusplus */


#ifdef __cplusplus
}
#endif /* __cplusplus */
#endif /* ${guard} */
EOF

echo "Header guard inserted: ${guard}"
