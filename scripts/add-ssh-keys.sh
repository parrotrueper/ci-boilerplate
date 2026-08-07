#!/usr/bin/env bash
# Exit on error
set -eEuo pipefail

# shellcheck source=/dev/null
. ci/functions.sh

# Error handling
trap 'err "ERROR at $0 line ${BASH_LINENO[0]}. Exiting."; exit 1' ERR

# shellcheck source=/dev/null
. .env
is_docker=$(is_in_container)

if [[ "${is_docker}" = "yes" ]]; then
	# shellcheck source=/dev/null
	. .keynames

	# Check if ssh-agent is running; if not, start it
	if [[ -z "${SSH_AGENT_PID}" ]]; then
		eval "$(ssh-agent -s)" || true
	fi

	# Loop through each key name in the array and add it to the agent
	for key in "${key_names[@]:?}"; do
		if [[ -f /home/${DKR_FW_USER:?}/.ssh/${key} ]]; then
			ssh-add "/home/${DKR_FW_USER:?}/.ssh/${key}"
		fi
	done

else
	warn "You are not ${DKR_FW_USER:?}"
	fatal 1 "You are not inside a docker container!"
fi
