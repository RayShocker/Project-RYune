#!/bin/bash
# Runs the installer tests and the build tests. See tests/installer/run_all.sh for the installer options (--big, --mutations).
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
bash "$HERE/build/run_all.sh" || exit 1
bash "$HERE/installer/run_all.sh" "$@"
