#!/usr/bin/env bash
# Compatibility entry for the Linux instructions.
set -euo pipefail
[[ $(uname -sm) == 'Linux x86_64' ]]
exec python3 "$(dirname "$0")/setup.py" "${1:?new absolute directory required}"
