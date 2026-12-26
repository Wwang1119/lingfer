#!/bin/sh
# Same parser, allowlist and secrets checks as the mobile build command.
set -eu
exec python3 -B "$(dirname "$0")/mobile_build.py" check "$@"
