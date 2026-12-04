#!/bin/bash

# This script checks if the Dockerfiles define a non-root USER.
# It exits with an error if the USER is not set, is root, or is 0.

set -euo pipefail

DOCKERFILES=("rhino-horn/Dockerfile" "rhino-horn/Dockerfile.dev")

check_dockerfile() {
  local dockerfile_path="$1"

  # 1. Check if any USER directive exists at all
  if ! grep -E -q -i '^[[:space:]]*USER[[:space:]]+' "$dockerfile_path"; then
    echo "Error: $dockerfile_path does not define a USER directive. Container will run as root."
    return 1
  fi

  # 2. Extract the last USER directive in the file (handles multi-stage builds correctly)
  local last_user
  last_user=$(grep -E -i '^[[:space:]]*USER[[:space:]]+' "$dockerfile_path" | tail -n 1 | awk '{print $2}')

  # 3. Validate that the user is not root or UID 0
  if [[ "$last_user" == "root" ]] || [[ "$last_user" == "0" ]]; then
    echo "Error: $dockerfile_path explicitly sets USER to '$last_user'. This violates security standards."
    return 1
  else
    echo "Success: $dockerfile_path defines a secure non-root user setup ('USER $last_user')."
  fi
}

failed=0
for dockerfile in "${DOCKERFILES[@]}"; do
  if [[ ! -f "$dockerfile" ]]; then
    echo "Error: $dockerfile not found."
    failed=1
    continue
  fi
  check_dockerfile "$dockerfile" || failed=1
done

exit "$failed"
