#!/usr/bin/env bash
#
# 兼容入口：等价于 `tools/macos/tb debug ...`（经 scripts/tb 转发）。
# 安全约束保持不变：--target 必填且无默认值，只接受 r7ka8p1jf / r7ka8p1kf。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "${SCRIPT_DIR}/tb" debug "$@"
