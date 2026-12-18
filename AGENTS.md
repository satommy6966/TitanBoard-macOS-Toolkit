# AGENTS.md — TitanBoard macOS 工作区

给其他 AI/人类协作者的短入口。**先读完本文件，再读
[docs/agent-handoff.md](docs/agent-handoff.md)**。

## 项目

在 Apple Silicon macOS 上用 RT-Thread SDK 开发 / 烧录 / 调试 TitanBoard（RA8P1）。
统一入口 `tools/macos/tb`，实现 `tools/macos/tbtool/`。`tools/macos/` 是可放入官方
SDK 的独立工具目录（官方布局）与当前工作区（独立布局）共用的源码树；
`scripts/tb`、`scripts/*.sh` 只是兼容包装。

## 硬规则

1. **只读参考目录**（`TB_REFERENCE_DIR`，见本地配置）：不改源文件，不覆盖 zip。
   仅在确认是构建误产物时清理生成物（`.o/.d/.a/.pyc`、`__pycache__`）。
   构建时 SDK 的 `libraries/HAL_Drivers` 必须使用
   `variant_dir='build/libraries/HAL_Drivers'`，并设置
   `PYTHONDONTWRITEBYTECODE=1`。
2. **烧录/调试必须显式 `--target r7ka8p1jf` 或 `r7ka8p1kf`**，无默认值，
   不猜目标，不放宽 `ALLOWED_TARGETS`，不增加绕过开关。只接受
   `RA4M2 CMSIS-DAP Probe`；多探针用 `--probe UID`。
   `ALLOWED_TARGETS` 只能缩小 `tools/macos/tbtool/hardware.py` 中的固定支持列表。
   `tb debug` 的 pyOCD 附加参数只允许 `tools/macos/tbtool/pyocd_runner.py` 白名单
   内的项；必须保持 `--no-config`、空 `--script`、固定 `-t`/`-u`/`--pack` 的注入。
3. **硬件操作前保持探针在线**：先 `tb serial` 或 `tb hold`，或给命令加
   `--keepalive`。多板时用 `--probe UID` 绑定探针与对应虚拟串口。没有准备好替代
   保活时，不要结束现有 `hold-titanboard-serial.py` 进程。
4. **自测不接触硬件**：`tools/macos/tests/` 不烧录、不访问真实串口（用伪终端）。
5. **不联网安装依赖**。
6. **工程选择与清理不得静默回退**：未知工程名必须报错；`clean` 的
   `scons -c` 失败时不得继续删除 `rtthread.*`。`tb vscode` 生成文件受文件哈希保护，
   不要移除 `.vscode/titanboard-toolkit.json` 的哈希校验；`clean --dry-run/-n` 以及
   `SCONSFLAGS` 中包含预演参数时也必须保留 `rtthread.*`。`clean` 必须显式保护
   信息查询/交互/局部清理请求：`-h/--help/-H/--help-options/-v/--version`、
   `--interactive`、`--dry-run/--just-print/--recon/--no-exec/-n`（含 `SCONSFLAGS`）、
   显式目标（局部清理）以及 `scons -c` 非零返回都保留 `rtthread.*`。只有在通过
   共享工程安全检查、SCons 返回 0 且上述请求均不存在时，才视为确认的普通完整清理：
   此时即使 SCons 已没有对象可删，也要幂等删除残留的 `rtthread.hex/.bin/.elf/.map`。
   SCons 参数按 4.x 语义解析：`SCONSFLAGS.split()` 先于 argv；`parser.largs`（字面
   `--` 之前）中含 `=` 的 token 是变量赋值（如 `DEBUG=1`），不是目标；字面 `--`
   之后的 token 即使含 `=` 也是显式目标。`tb` 自身的 `--` 分隔符先被移除，不会作为
   SCons 的 `--` 传入。`tb build` 与 `tb clean` 共用工程安全检查并先于 scons 执行，
   不得绕过：注释中的 `variant_dir` 不算数；`-C/--directory`、`-f/--file`、`-D`、
   `-u/-U` 等改变实际工程目录或 SConstruct 的参数（含 `SCONSFLAGS`）必须拒绝；
   未适配工程不得调用 scons 污染/清理共享 SDK。`--probe` 无法确认设备身份时不得用
   端口名模糊匹配，应报错：`tb serial` 提示 `--port`/`--probe`；`tb hold` 提示改用
   `tb serial --port`。自动选择（无 `--port`、无 `--probe`）遇到多个候选串口时
   `tb serial`（含交互和 `--send`）必须立即失败并提示 `--probe <UID>` / `--port <DEV>`，
   不得等待后改用剩余板卡；零设备等待、显式 `--port` 优先级与精确 `--probe` UID
   语义保持不变。
7. **保持双布局兼容**：`tools/macos/` 同时运行在当前工作区（`projects/`、根
   `config/`）和官方 SDK（`project/`、`tools/macos/config/`）布局中，不得写死其中
   一种的路径；`tb new` 不得把源工程的 `rt-thread`/`libraries` 链接解引用复制。
8. **每个改动同步文档**：README、docs/toolkit.md、docs/verification-log.md、
   CHANGELOG.md、docs/agent-handoff.md、docs/macOS-development.md（状态/待办/
   日期/环境变化），以及 `tools/macos/README*.md` 中受影响的工具说明。
   如实标注已验证 / 部分验证 / 未验证。

## 常用命令

```bash
tools/macos/tb doctor
tools/macos/tb list --sdk
tools/macos/tb setup
tools/macos/tb build -p Titan_basic_blink_led -j8 -s
tools/macos/tb new MyProject --from Titan_template
tools/macos/tb serial
tools/macos/tb hold --probe <UID>
tools/macos/tb flash -p Titan_basic_blink_led --target r7ka8p1kf --probe <UID> --keepalive
tools/macos/tb debug -p Titan_basic_blink_led --target r7ka8p1kf --probe <UID> -- --connect attach
tools/macos/tb selftest
SDK_ROOT=<SDK 路径> bash tools/macos/tests/run-standalone.sh
```

`scripts/tb` 与旧 `scripts/*.sh` 仍可用，但新文档、任务与 PR 结构以
`tools/macos/tb` 为准。

## 当前状态（详见接力指南与验证日志）

- 工具链 v0.3.4；本轮 `tb doctor` 17/17 通过；
  自测总数 97 项（本轮在无硬件的隔离工作区运行，96 项通过、1 项 SDK_ROOT 检查
  因无 SDK 跳过）；最终自测 97/97 通过；独立测试有 SDK 时 97/97、无 SDK 时 96 通过 + 1 跳过。
- 已验证：doctor/list/targets/setup/new/build/clean/vscode/flash、GDB server +
  gdb attach/detach、伪终端串口读写；`--probe` 按 USB 序列号匹配虚拟串口（保活与
  串口选择）；在本地 SDK 构造的官方布局中验证了测试、doctor/setup/new/build、
  clean 预演与一次硬件烧录（复用既有保活进程）；在官方 `main`（`fb9aecf`）真实
  克隆上验证了测试、setup/new/build、clean 预演、官方 main 固件烧录（复用保活、
  从零与等待重新插入 `--keepalive`）、真实串口控制台、未知占用者拒绝、运行中保活
  接管、GDB attach/detach 与 VS Code 路径；VS Code `cortex-debug` 1.12.1 在 GDB 13.2
  （`TB_GDB_PATH`）下完成根/工程配置的构建 → session → `hal_entry.c:44` 断点 →
  next → 结束。
- 示例覆盖：本地 SDK 1.0.0 的 12 个新增示例中 7 个可构建、5 个因源码/API 不匹配
  失败（详见 [docs/sdk-example-build-matrix.md](docs/sdk-example-build-matrix.md)）。
- v0.3.1 已修复（2026-12-17 审查）：`SCONSFLAGS=-n` 等预演参数不再误删固件；
  `tb build` 构建前预检 SConstruct，未适配的官方原始示例会被拒绝（不会写共享 SDK）；
  `--probe`/串口选择对带明确 USB 序列号的设备只做 UID 精确匹配（当时对无序列号
  设备仍保留端口名回退，v0.3.2 已取消）。
- v0.3.2 已修复（2026-12-17 晚审查）：`clean -- --help/--version` 等查询不再误删
  固件；build/clean 共用工程安全检查并拒绝改变工程目录/SConstruct 的 SCons 参数
  （含 `SCONSFLAGS`），排除注释中的 `variant_dir`；无 USB 序列号的设备在指定
  `--probe` 时不再按端口名回退，而是提示 `--port`。
- v0.3.3 已修复（2026-12-17 深夜扩展测试）：指定目标的 `clean` 只清理该目标并保留
  `rtthread.*`；SCONSFLAGS 与 argv 按 SCons 实际顺序统一解析（修复 `-- --` 绕过）；
  `tb hold` 的串口错误提示改为指向 `tb serial --port <DEV>`。`--probe` 无法确认
  设备身份时仍不猜测端口；keepalive 路径同样给准确建议。
- v0.3.4 已修复（隔离硬件无关自测）：`clean` 的变量赋值 `DEBUG=1`（argv/`SCONSFLAGS`）
  不再被误判为显式目标；字面 `--` 后的含 `=` token 仍按目标处理；新增
  `-h/--help/-H/--help-options/-v/--version/--interactive/--interact/-q/--question` 显式保护；确认的普通完整
  清理在 SCons 无对象可删时也会幂等删除残留 `rtthread.*`。`tb serial` 自动选择遇到
  多个候选串口时在打开串口/发送前立即失败，并提示 `--probe <UID>` / `--port <DEV>`。
  本轮未做真实板卡、烧录或真实双板验证。
- 未验证：真实双板硬件、显示/网络/USB/NPU 等更多示例、完整双核与 rpmsg 工作流。
  默认 Arm GNU Toolchain 15.3.1 的 GDB 16.3.90 对项目 ELF 执行 `-break-insert` 会
  SIGSEGV（attach/detach 正常）；VS Code 调试请用本地 `local.env` 的 `TB_GDB_PATH`
  指向可用 GDB（本机为 e2 studio 的 13.2 GDB）后重新 `tb vscode`。
- 本机临时状态（工作区绝对路径、当前探针 UID/串口/保活 PID/板卡）见
  `docs/local-status.local.md`（若存在，不纳入 Git）；公开仓库不记录这些值。

## 更多

- [README.md](README.md) — 快速开始与命令表。
- [tools/macos/README_zh.md](tools/macos/README_zh.md) — 工具自身说明（中文）。
- [tools/macos/README.md](tools/macos/README.md) — toolkit README (English).
- [docs/toolkit.md](docs/toolkit.md) — 工具链实现与扩展约定。
- [docs/macOS-development.md](docs/macOS-development.md) — 硬件/探针/串口资料。
- [docs/agent-handoff.md](docs/agent-handoff.md) — 待办与接力检查清单。
- [docs/verification-log.md](docs/verification-log.md) — 验证证据。
- [docs/hardware-validation-runbook.md](docs/hardware-validation-runbook.md) — 剩余硬件验证操作单。
