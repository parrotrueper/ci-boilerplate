#!/usr/bin/env bash
# Exit on error
set -euo pipefail

# use with caution, this will remove all docker images and volumes on the host
# machine
docker system prune -a
docker volume prune -a
