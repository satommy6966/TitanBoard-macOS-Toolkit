#!/usr/bin/env bash
#
# 兼容入口：等价于 `tools/macos/tb build ...`（经 scripts/tb 转发）。
# 保留旧用法 `scripts/build.sh -j8 -s`；也可用 `-p NAME` 或位置参数指定工程。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "${SCRIPT_DIR}/tb" build "$@"
