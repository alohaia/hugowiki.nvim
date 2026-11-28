#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
STATE=$(mktemp -d)
trap 'rm -rf "$STATE"' EXIT

XDG_STATE_HOME="$STATE" NVIM_LOG_FILE=/dev/null nvim --headless --clean \
    --cmd "set rtp+=$ROOT" \
    -l "$ROOT/tests/run.lua"
