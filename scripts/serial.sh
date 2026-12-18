#!/usr/bin/env bash
#
# 兼容入口：等价于 `tools/macos/tb serial ...`（经 scripts/tb 转发）。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "${SCRIPT_DIR}/tb" serial "$@"
