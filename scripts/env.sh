#!/usr/bin/env bash
#
# 兼容入口：真正的环境解析位于 tools/macos/env.sh。
# 供仍使用 `source scripts/env.sh` 的旧脚本/人工操作使用。
_TB_OLD_ENV_SHIM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
. "${_TB_OLD_ENV_SHIM_DIR}/../tools/macos/env.sh"
unset _TB_OLD_ENV_SHIM_DIR
