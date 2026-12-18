#!/usr/bin/env bash
#
# 兼容入口：等价于 `tools/macos/tb setup ...`（经 scripts/tb 转发）。
# 不带参数时为全部工程建立 SDK 链接；可传工程名只处理指定工程。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "${SCRIPT_DIR}/tb" setup "$@"
