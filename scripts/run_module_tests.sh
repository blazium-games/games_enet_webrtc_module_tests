#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="${BLAZIUM_BIN:-blazium}"
export SIGNAL_LIVE=1
exec "$BIN" --headless --path "$ROOT" -s run_tests.gd
