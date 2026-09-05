#!/usr/bin/env bash
# Compatibility entry point: use the workspace's pinned reproduction pipeline.
# The obsolete standalone clone/install driver remains in this file's history.
set -euo pipefail
workspace="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [ ! -f "$workspace/topo-slam-data/reproduce.sh" ] || [ ! -f "$workspace/scripts/check_repo_pins.py" ]; then
    echo 'Use the complete topo-slam-workspace checkout with initialized submodules.' >&2
    exit 1
fi
exec bash "$workspace/reproduce.sh" "$@"
