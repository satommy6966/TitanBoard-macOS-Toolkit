# Changelog

## 0.3.4（SCons 赋值/清理与串口歧义修复）

修复 v0.3.3 的两项已确认缺陷，不新增功能：

### Fixed

- **`clean` 不再把 SCons 变量赋值当成显式目标**：对齐 SCons 4.x Main.py 的解析语义。
  `SCONSFLAGS.split()` 先于 argv；`parser.largs`（字面 `--` 之前）中含 `=` 的 token
  按变量赋值处理（例如 `DEBUG=1`，无论来自 argv 还是 `SCONSFLAGS`），不再触发“局部
  清理”保护而留下固件。字面 `--` 之后的 token 即使含 `=` 仍按显式目标处理。`tb` 自己
  的 `--` 分隔符会先被移除，不会当作 SCons 的 `--`。保留 `-C/-f/-D/-u/-U` 等共享工程
  安全检查与 `SCONSFLAGS` 优先顺序。
- **显式保护查询/交互/预演请求**：`clean` 现在显式识别
  `-h/--help/-H/--help-options/-v/--version/--interactive/--interact/-q/--question` 以及
  `-n/--dry-run/--just-print/--recon/--no-exec`（含 `SCONSFLAGS` 与短选项组合），
  这些调用以及 `scons -c` 非零返回、显式目标的局部清理都会保留 `rtthread.*`。
- **确认的普通完整清理可幂等删除残留固件**：当工程安全检查通过、`scons -c` 返回 0
  且没有上述查询/预演/交互/显式目标时，即使 SCons 已无对象可删（项目快照没有新增
  删除），也会删除残留的 `rtthread.hex/.bin/.elf/.map`；重复 clean 幂等且不报错。
  错误返回、预演、查询/交互与局部清理仍严格保留固件。
- **`tb serial` 多板歧义立即失败**：自动选择（无 `--port`、无 `--probe`）检测到两个
  以上候选探针/串口时，`_wait_for_port` 立即抛出错误，不再等待后选中剩余板卡；
  交互会话与 `--send` 都在 `os.open`/写入前失败，并提示 `--probe <UID>` 或
  `--port <DEV>`。零设备等待、显式 `--port` 优先级、`--probe` 精确 UID 语义以及
  无 USB 序列号设备的快速失败保持不变。

### Verification

- 隔离工作区硬件无关自测：
  `python3 -m unittest discover -s tools/macos/tests -p test_toolkit.py` →
  **97 项，96 通过，1 跳过**（未配置 SDK_ROOT 时跳过 SDK 检查；82 → 97，新增 15 项）。
- 新增测试覆盖：argv/`SCONSFLAGS` 赋值不是目标、字面 `--` 后的 `=` 是目标、无对象
  时幂等清理残留固件、局部清理保留额外固件、SCons 失败保留固件、查询/交互/预演保留
  固件、版本文本、双板歧义快速失败（含 `--send` 与交互）、两板变一板不打开/写入、
  零设备等待后选择、显式 `--port` 绕过扫描、已知 UID 选择与未知序列号快速失败。
- 本轮未运行真实板卡、烧录或真实双板硬件验证。最终自测 97/97；独立测试有 SDK 时 97/97、无 SDK 时 96 通过 + 1 跳过。

- 最终复验：本机自测 97/97；独立包带 SDK 97/97、不带 SDK 96 通过 + 1 跳过；环境检查 17/17。官方 SDK 临时副本中实测两种 DEBUG=1 完整清理、残留固件二次清理、局部清理、预演和查询保护、跨工程拦截，SDK 构建残留为 0。真实双板仍待验证。

## 0.3.3 — 2026-12-17（局部清理、SCONSFLAGS 顺序与 hold 提示修复）

响应 v0.3.2 扩展测试的 3 项问题：

### Fixed

- **局部清理不再误删全部固件**：`tb clean ... -- <目标>` 现在先识别显式 SCons 目标
  （包括 `SCONSFLAGS` 里的目标，并正确跳过 `-j 8`、`--jobs 8` 等选项值），只让
  SCons 清理指定目标，不再额外删除 `rtthread.*`。只有没有显式目标、且项目文件快照
  确认 SCons 实际清理时，才执行完整清理的固件删除。
- **对齐 SCons 的环境变量/命令行参数解析顺序**：SCons 4.x 实际使用
  `SCONSFLAGS.split() + argv[1:]`，环境参数先于 argv 解析。Toolkit 的工程切换检查、
  预演检查和目标识别都改为同一顺序（环境优先）；修复
  `SCONSFLAGS="-C ../Other" tb build -p Blink -- --` 因 argv 中的 `--` 提前终止扫描
  而漏检 `-C` 的绕过；同样的 clean 组合也被拒绝。仍拒绝 `-C/--directory`、
  `-f/--file/--makefile/--sconstruct`、`-D`、`-u/--up/--search-up`、`-U`。
- **按命令给出准确的串口提示**：`select_port()` 不再把 `--port` 硬编码进通用错误。
  `tb serial` 仍提示 `--port <DEV>`；`tb hold` 明确提示“不支持 `--port`，请改用
  `tb serial --port <DEV>`（同时保活）或修复 USB 序列号”；keepalive 路径也提示
  `tb serial --port <DEV>`；未指定 `--probe` 的多串口 ambiguous 只建议 `--probe`。

### Verification

- `tools/macos/tb selftest` / `run-tests.sh`：**82 项通过**（77 → 82，新增 5 项）；
  `run-standalone.sh` 带 `SDK_ROOT` 82 项通过；无 SDK 81 通过 + 1 跳过。
- 真实工作区：`tb clean -p Titan_basic_blink_led -- build/board/ra8_it.o` 只删除该
  对象（72 → 71 个 `.o`），`rtthread.*` 保持 3 → 3，随后 `tb build` 恢复对象成功。
- 真实复现：`SCONSFLAGS="-C ../Titan_basic_blink_led" tb build -p
  Titan_basic_blink_led -- --` 与对应的 clean 组合均返回 2，未调用 scons。
- `tb hold` 在无 USB 序列号且 `--probe` 无法确认时返回 1，提示改用
  `tb serial --port <DEV>`；`tb serial` 仍立即失败并提示 `--port`。
- 本轮未烧录、未修改硬件；官方 PR 仍暂缓。

## 0.3.2 — 2026-12-17（SCons 参数边界与清理确认修复）

响应 2026-12-17 晚审查，只修边界安全问题，不新增功能：

### Fixed

- **`clean` 的帮助/版本查询不再误删固件**：`scons -c --help` / `--version` 返回 0
  但没有执行清理，旧逻辑仍会删除 `rtthread.*`。现在 `tb clean` 在 scons 返回 0 后
  比较执行前后的项目文件快照，只有确认 SCons 实际删除了项目文件时才额外删除
  `rtthread.*`；查询类操作保留固件并打印说明。
- **`build` / `clean` 共用工程安全检查**：
  - SConstruct 适配检查改用 Python `tokenize` 解析，注释中的 `variant_dir` 不再
    算数；必须存在带 `variant_dir='build/libraries/HAL_Drivers'` 的活跃
    `SConscript(HAL_Drivers)` 调用。构建和清理都会执行该检查。
  - 两个命令都拒绝会改变实际工程目录或 SConstruct 的 SCons 参数：
    `-C/--directory`、`-f/--file/--makefile/--sconstruct`、`-D`、
    `-u/--up/--search-up`、`-U`；同时扫描 argv 与 `SCONSFLAGS`（支持短选项组合和
    `-Cdir` / `--directory=dir` 写法）。命中时返回 2，不调用 scons。
  - `tb clean` 对未适配的 SDK 原始示例同样拒绝，避免通过 SCons 删除共享 SDK 中
    已有对象文件。
- **USB 序列号缺失时不再按端口名模糊选择串口**：`select_port()` 在 `--probe` 指定
  且存在无 USB 序列号设备、无法确认身份时返回错误并提示 `--port <DEV>`，不自动
  挑选端口；`tb serial` / `tb hold` 对该错误立即失败，keepalive 路径也报错。
  显式序列号仍要求完整 UID 匹配（大小写不敏感），端口名回退已移除。

### Verification

- `tools/macos/tb selftest` / `run-tests.sh`：**77 项通过**（70 → 77，新增 7 项）。
- `run-standalone.sh`：带 `SDK_ROOT` 时 77 项通过；不带时 76 项通过、1 项跳过。
- 真实工作区：`tb clean -p Titan_basic_blink_led -- --help` 与 `--version`（以及
  `SCONSFLAGS` 对应写法）均退出码 0、`rtthread.*` 3 → 3；不带查询参数的真实
  `tb clean` 仍退出码 0、清理固件与对象，随后 `tb build` 重建成功（3 个文件）。
- `SCONSFLAGS="-C ../Titan_basic_buzzer" tb build -p Titan_basic_blink_led` 与
  命令行 `-- -C ...` 均返回 2，未调用 scons。
- 临时官方布局中未适配的原始 `Titan_basic_blink_led`：`tb clean` 返回 2，未调用
  scons，共享 SDK 中预先放置的 `drv_common.o` 保留。
- 无 USB 序列号设备 + `--probe ABC12`/`ABC1231`：返回错误并提示 `--port`，
  `select_port()` 不选中任何端口；`tb serial` 等待逻辑立即失败。
- 本轮未烧录、未修改硬件；官方 PR 仍暂缓。

## 0.3.1 — 2026-12-17（审查修复）

响应 2026-12-17 的审查，只修三个安全问题，不新增功能：

### Fixed

- **`clean` 预演经 `SCONSFLAGS` 仍误删固件**：`tb clean` 现在联合检查命令行参数和
  `SCONSFLAGS` 环境变量中的 SCons 预演参数（`-n`、`--dry-run`、`--just-print`、
  `--recon`、`--no-exec` 及短选项组合）。例如
  `SCONSFLAGS=-n tools/macos/tb clean -p Blink` 不再删除 `rtthread.*`。
- **直接构建未适配官方示例会污染 SDK**：`tb build` 在调用 scons 之前检查工程
  SConstruct 的 `HAL_Drivers` 输出是否重定向到 `build/libraries/HAL_Drivers`。
  未适配的原始 SDK 示例（包括官方布局中直接构建 `project/Titan_basic_blink_led`）
  会以退出码 2 被拒绝，不会调用 scons 或写入共享 SDK 的 `.o/.d/.a`；提示改用
  `tb new NAME --from <示例>`。已适配工程与 `tb new` 流程不变，文档补充了显式警告。
- **多板串口可能按端口名误匹配 UID**：`select_port()` 对带有明确 USB 序列号的设备
  只接受大小写不敏感的完全匹配；UID 前缀/后缀不再通过端口名子串命中。原先的
  端口名回退仅适用于 USB 序列号为空的设备。`--probe` 的 pyOCD 探针选择原本就是
  精确匹配，本次未改。

### Verification

- `tools/macos/tb selftest` 与 `bash tools/macos/tests/run-tests.sh`：**70 项通过**。
- `run-standalone.sh`：带 SDK 时 **70 项通过**；无 SDK 时 **69 项通过，1 项跳过**
  （SDK_ROOT 检查）。
- 真实工作区：`SCONSFLAGS=-n tools/macos/tb clean -p Titan_basic_blink_led` 退出码 0，
  `rtthread.*` 文件数 3 → 3；`tb build` 的适配预检对已适配工程放行。
- 临时官方布局：对原始 `project/Titan_basic_blink_led` 执行
  `tb build -p Titan_basic_blink_led -j8 -s` 退出码 2，未调用 scons，
  `libraries/HAL_Drivers` 未生成 `.o/.d`。
- 模拟双板 UID：`ABC123` 命中；`ABC12`、`ABC1231` 均不选任何串口；USB 序列号为空的
  设备仍保留端口名回退。
- 本轮未执行烧录，也未修改硬件或开发板固件；官方 PR 仍然暂缓。

## 0.3.0 — 2026-12-16（官方 SDK 布局与多板保活）

### Added

- **官方 SDK 布局支持**：工具源码迁入 `tools/macos/`（`tb`、`tbtool/`、
  `env.sh`、`hold-titanboard-serial.py`、`pyocd_noop.py`、`tests/`、
  `config/local.env.example`、`README.md`、`README_zh.md`）。工具自动识别：
  - 工作区布局：`projects/` + 根 `config/local.env` + 外部 `SDK_ROOT`；
  - 官方 SDK 布局：`<sdk>/tools/macos/` + `<sdk>/project/` +
    `tools/macos/config/local.env`，`SDK_ROOT` 默认仓库根。
- **多板探针-串口绑定**：用 CMSIS-DAP USB 序列号（即 pyOCD 探针 UID）匹配虚拟
  串口。`--keepalive` 只检查/复用/启动所选探针的串口；新增 `tb hold --probe UID`
  与 `tb serial --probe UID`。多串口且未给 `--probe` 时明确报 ambiguous。
- 新增 `tools/macos/tests/run-standalone.sh` 的新布局实现与官方布局相关测试
  （布局识别、SDK 路径、`copy_example` 忽略 setup 链接、`--probe` 串口匹配、
  目标端口占用过滤、keepalive/serial 参数透传、SDK 布局 VS Code 路径）。
- 新增 [SDK 示例构建覆盖矩阵](docs/sdk-example-build-matrix.md)：记录本地 SDK 1.0.0
  的 12 个新增示例 `tb new`/build 结果及 5 个源码级阻塞。

### Changed / Fixed

- `scripts/tb`、`scripts/env.sh`、`scripts/*.sh` 改为兼容包装，委托给
  `tools/macos/`；旧命令路径仍可用。
- `tb new` 复制示例时忽略源工程的 `.vscode` 以及由 `tb setup` 创建的
  `rt-thread`/`libraries` 符号链接，避免在官方布局中先 `setup` 后 `new` 时把
  SDK 内容解引用复制进新工程（随后重新建立链接）。
- VS Code 任务/启动配置按布局生成路径（`tools/macos/tb`、`project/`、
  `tools/macos/config/`）；标记来源改为稳定的 `tb vscode`，并接受旧
  `scripts/tb vscode` 标记；未被人工修改的旧配置可自动升级。
- `tb doctor` 的串口项列出 RA4M2 端口、USB 序列号与占用 PID；配置/pack 链接路径
  随布局选择；输出标签改为 `local config`、`pack link`。
- 源码目录与文档路径更新：`docs/macos-development-guide.md` 更名为
  `docs/macOS-development.md`，与建议的官方 PR 结构一致；`tools/macos/README*.md`
  为可提交工具目录说明。
- VS Code launch 配置补充 `serverpath`/`gdbPath`/`armToolchainPath` 与 pyOCD 0.45.1
  的 `overrideGDBServerStartedRegex`；新增本地配置 `TB_GDB_PATH`，用于把可用的
  `arm-none-eabi-gdb` 路径写入根/工程 launch 配置（规避默认 GDB 15.3.1 的
  `-break-insert` 崩溃）。
- 工具自测增至 **65 项**；`tools/macos/tests/run-standalone.sh` 在有/无 SDK 时
  均通过。

### Verification

- 在本地 SDK 构造的官方布局暂存目录（`project/`、`rt-thread/`、`libraries/`、
  `tools/macos/`）中通过：65 项测试、`tb doctor` 17/17、`setup`、先 `setup` 后
  `new`、`build`、`clean -- --dry-run`（3→3）、VS Code 路径检查，以及一次
  `tb flash --probe <UID> --keepalive`（复用既有保活进程，pyOCD 退出码 0）。
- 在官方 `main` 真实稀疏克隆（commit `fb9aecf`）中复制 `tools/macos/` 后通过：
  65 项测试、`doctor` 17/17（硬件在线）、`setup`、先 `setup` 后 `new`、Blink
  `build`、`clean --dry-run`（3→3）、VS Code 路径检查；SDK 参考目录无构建产物。
- 2026-12-16 23:40 开发板重新连接后完成硬件实测：
  - 官方 `main` 构建的 Blink 通过“复用既有保活”和“停止保活后从零 `--keepalive`”
    两条路径烧录成功（pyOCD 退出码 0，SHA-256 `66015f...`）；
  - 探针完全离线时先启动 `tb flash --keepalive --keepalive-timeout 300`，用户重新插回
    USB-DBG 后自动打开串口并完成烧录（等待重新插入分支通过）；
  - 真实串口控制台首次捕获成功（boot banner、`msh >`、`help` 列表、LED 日志）；
  - 独立 Python 占用者被 `--keepalive` 明确拒绝（返回 2、未烧录）；
  - `tb debug --keepalive` 运行中终止外部 holder 后，watcher 自动启动托管保活，
    串口/探针持续在线且 GDB attach/detach 仍成功；
  - 官方 `main` 固件上 GDB server + `arm-none-eabi-gdb` attach/detach 通过；
  - `tb serial --probe` 与 `tb hold --probe` 按 UID 正确绑定并保持探针在线。
- 用户授权安装 `marus25.cortex-debug` 1.12.1 后在 VS Code 1.149.0 上实测
  （GDB 13.2 + `TB_GDB_PATH`）：根配置与工程配置均完成 `preLaunchTask` 构建 →
  session → `main`（`ra_gen/main.c:5`）→ `hal_entry.c:44` 断点 → next 到第 45 行 →
  结束；默认 GDB 15.3.1 的 `-break-insert` 会 SIGSEGV（见限制）。
- 本地 SDK 1.0.0 的示例构建覆盖见 [docs/sdk-example-build-matrix.md](docs/sdk-example-build-matrix.md)：
  12 个新增示例中 7 个构建通过，5 个因源码/SDK/FSP/RT-Thread 接口不匹配失败；
  `tb new` 对全部测试示例成功。
- 详细证据见 [docs/verification-log.md](docs/verification-log.md) 的 v0.3.0 及后续条目。

### Not verified / limitations

- 默认 Arm GNU Toolchain 15.3.1 的 GDB（16.3.90）对项目 ELF 执行 `-break-insert`
  会 SIGSEGV（`code_breakpoint::code_breakpoint`）；`tb debug` 的 attach/detach
  不受影响。VS Code 断点/单步需用 `TB_GDB_PATH` 指向可用的 GDB（本机为 e2 studio
  的 13.2.Rel1 GDB）后重新 `tb vscode`。未在真实 UI 中点击目标选择器，也未在
  VS Code 中验证多探针选择。
- 真实双板 TitanBoard 尚未验证（当前只有一块板）。
- 官方 `main` 真实克隆只稀疏检出了 `project/Titan_basic_blink_led`、`rt-thread/`、
  `libraries/`；官方 `main` 的完整示例列表与显示/网络/USB/NPU 等示例未覆盖，
  完整双核/rpmsg 工作流也未验证。
- 官方 PR 尚未实际推送/创建；用户选择先保留本地分支/补丁（暂不推送）；VS Code 已
  补测，剩余为真实双板、更多示例/双核工作流。流程见
  `docs/hardware-validation-runbook.md` 与 `docs/agent-handoff.md`。

## 0.2.2 — 2026-12-16（可靠性与独立环境修复）

响应 2026-12-16 的第二次审查，集中在预演安全、不可扩大的硬件白名单、独立环境
测试与公开发布前的脱敏。

### Fixed

- **clean 预演不再删除产物**：检测 `-n`、`--dry-run`、`--just-print`、`--recon`、
  `--no-exec` 等 SCons 预演参数；即使 SCons 返回 0，也不再执行工具自己的
  `rtthread.*` 删除。
- **目标白名单不可通过配置扩大**：固定 RA8P1 支持列表移入
  `tbtool/hardware.py` 的 `SUPPORTED_TARGETS`；`ALLOWED_TARGETS` 只能从中缩小。
  不受支持的配置项会被忽略并在 `tb doctor`/`tb targets` 中告警；
  `validate_target()` 同时检查固定列表和配置子集。
- **自测不再依赖预置工程**：移除对工作区 Blink/Buzzer/默认工程的强制要求；
  工程相关测试改用临时目录或假 pyOCD/scons 环境。完整 53 项测试已在不含
  `projects/` 的独立临时副本中通过。
- 新增 `tests/run-standalone.sh`：仅复制 `scripts/`、`tests/` 到临时目录后运行
  同一套自测，便于检查是否有隐藏的项目/环境依赖。
- **公开文件脱敏**：删除 `env.sh` 中个人绝对路径兜底，改为从 `SDK_ROOT`
  或工作区相邻资料目录推导；验证日志/文档中的工作区路径、真实探针 UID、串口
  设备名和临时 PID 改为占位符；本机细节移入不纳入 Git 的
  `docs/local-status.local.md`。测试夹具也改用假探针 UID。
- 新增 `tb doctor` 的 `targets` 检查，当前诊断项为 17 项。

### Documentation

- README 增加“从空工作区开始”流程与 `clean --dry-run` 说明；`tb targets` 文档
  明确固定硬件支持列表和配置只能缩小。
- 接手指南分离公开状态与本机状态，并记录 v0.3.0 的官方 SDK `tools/macos/`
  目录迁移方向（尚未实现）。

### Not fixed / future

- 多板场景下 `--keepalive` 仍不能按 `--probe` 选择对应串口；自动串口定位会在
  多块 RA4M2 时歧义退出。已明确记录为后续增强。
- v0.3.0 的官方 SDK 目录迁移未在本版本实施。

## 0.2.1 — 2026-12-16（安全与可靠性修复）

响应 2026-12-16 的代码审查（P0/P1/P2），不改变 v0.2.0 的基本命令结构。

### Security

- `tb debug` 的 pyOCD 附加参数改为**严格白名单校验**，且必须位于 `--` 之后。
  拒绝 `-t/--target`、`--pack`、`--config`、`--no-config`、`--script`、
  `-O`、`-u/--uid/--probe`、`-j/--project/--dir`、`--cbuild-run`、`-c/--command`、
  `-da/--daparg` 以及任何未知选项/位置参数；短选项拼接形式（如 `-tfoo`）同样拒绝。
- `tb flash` / `tb debug` 始终注入 `--no-config` 与空脚本
  `scripts/pyocd_noop.py`，并固定 `-t <target>`、`-u <probe uid>`、`--pack <pack>`；
  项目内 `pyocd.yaml`/`pyocd_user.py` 不再能改变目标、pack 或探针。
- **探针身份绑定**：只接受 `RA4M2 CMSIS-DAP Probe`；检测到其他探针时拒绝并保持
  未烧录/未调试。多个 TitanBoard 探针时必须用 `--probe <Unique ID>` 显式选择；
  `tb doctor` 会显示 RA4M2 探针 UID，并提示多探针。
- `--keepalive` 只复用已识别为 `hold-titanboard-serial.py` 或 `tb serial` 的
  占用进程；仅有未知进程占用时拒绝执行。运行期间后台监视器持续检查保活状态，
  外部保活消失时尝试启动托管保活；最终仍丢失时给出明确警告。

### Fixed

- **误拼工程名不再回退到默认工程**：`build`/`clean`/`debug` 的第一个位置参数
  一律作为工程名校验；`flash`、`new` 同样严格。未指定工程但使用默认工程时会
  打印警告。
- `clean` 现在如果 `scons -c` 返回非零，会返回该失败码并**不删除**
  `rtthread.hex/.bin/.elf/.map`；找不到 scons/SDK 链接时也不再静默删除。
- `config/local.env` 中的 `TB_PROJECT` 现在会被读取并参与工程选择；优先级为
  `-p > TB_PROJECT（环境变量/local.env）> 当前目录 > 默认工程`。
- SDK 链接检测区分 `missing` / `broken` / `wrong`（指向其他 SDK）/ `file`；
  `tb doctor` 对失效或错误的符号链接给出警告，构建/清理会拒绝继续。
- VS Code 生成器在标记文件中记录每个生成文件的 SHA-256。文件被人工修改/删除、
  或遇到 v0.2.0 的无哈希旧标记时默认跳过，只有 `--force` 才覆盖。
- 根 VS Code 启动配置改为每个工程一个固定 Debug 配置，并配对固定的
  `TitanBoard: build [NAME]` 任务，避免 build 与 debug 各自选择工程导致不一致。
- 所有秒数参数拒绝 `NaN`/`Infinity` 和非正值。

### Documentation

- 修正 README 快速开始中“清理后立即烧录”的顺序问题；明确 `tb hold` 会读取并
  丢弃串口数据、不显示日志。
- 更新 CLI 参考、开发手册、接手指南、验证日志和 AGENTS 硬规则；记录新安全边界。

### Tests

- 自测由 26 项增加到 **52 项**：新增假 pyOCD CLI（确定性列出探针/记录命令）、
  探针身份与多探针选择、目标/配置/用户脚本覆盖拒绝、位置工程名拒绝、
  `clean` 失败保护、`local.env` 的 `TB_PROJECT`、断链/错链检测、
  VS Code 哈希保护与固定工程启动配置、非有限时间参数校验。
- 2026-12-16 硬件复测：硬化后的 `tb flash`（`--probe` + `--keepalive`）烧录
  Blink 成功；硬化后的 `tb debug` + `arm-none-eabi-gdb` attach/detach 成功，
  detach 后目标为 `Running [Secure]`。现有已识别保活进程被识别并复用。

## 0.2.0 — 2026-12-16

### Added

- 统一入口 `scripts/tb` 与 `scripts/tbtool/`（纯 Python 标准库）：
  `doctor`、`list`、`targets`、`setup`、`new`、`build`、`clean`、`flash`、
  `debug`、`serial`、`hold`、`vscode`、`selftest`。
- `tb doctor [--json]`：检查主机、工具链、SDK、pack（含目标解析）、工程链接、
  VS Code、串口占用、探针；新增 `reference hygiene` 检查。
- `tb new NAME [--from EXAMPLE]`：从 SDK 示例复制工程，自动适配 SConstruct/
  rtconfig.py，建立链接并生成 VS Code 配置。
- `tb serial`：读写串口终端，支持原始字节日志、发送命令、定时退出、等待超时。
  可替代只读保活脚本并让探针在线。
- `tb debug` / `tb flash` 的安全强化与 `--keepalive` 临时后台保活；串口已被
  保活进程占用时自动复用。
- 根 `.vscode/` 与每个工程 `.vscode/` 生成器：按住选择工程/目标，无默认目标；
  自动生成的配置带 `.vscode/titanboard-toolkit.json` 标记，避免误覆盖人工配置。
- 自测 `tests/`（26 项）：配置/工程解析、构建补丁幂等、SDK 链接、pack、探针、
  参考目录卫生、VS Code 生成、CLI 安全失败路径、伪终端串口读写。
- 文档：`docs/toolkit.md`、`docs/agent-handoff.md`、`docs/verification-log.md`、
  `docs/reference-materials.md`、`AGENTS.md`、本 changelog；重写 README。
- `scripts/serial.sh` 兼容入口。

### Fixed

- **SDK 参考目录污染**：原 SConstruct 把 `libraries/HAL_Drivers` 对象文件写入
  `SDK_ROOT/libraries/HAL_Drivers`，导致不同工程复用错误对象文件（链接时报
  undefined reference / CoreSight 警告）。所有工作区工程与 `tb new` 生成器改为
  `variant_dir='build/libraries/HAL_Drivers'`。
- 构建环境设置 `PYTHONDONTWRITEBYTECODE=1`，避免在 SDK `rt-thread/tools/` 留下
  `__pycache__`。
- 工作区旧脚本统一委托给 `tb`，修复旧 `setup.sh` 只处理 Blink 工程的限制。
- `hold-titanboard-serial.py` 复用共享的 `tbtool.ports.scan_ports`（行为不变，
  仍支持文档中的 `runpy` 用法）。

### Changed

- `scripts/env.sh` 简化为配置解析层（不再包含 shell 工具函数）；配置可由
  `config/local.env` 覆盖，pack 默认路径可由 `SDK_ROOT` 父目录推导。
- `build.sh`、`clean.sh`、`setup.sh`、`flash.sh`、`debug.sh` 变为 `scripts/tb`
  的兼容包装；行为与安全约束保持。
- `tb setup` 缺省为**全部**工作区工程建链，并建立 `config/packs/` 稳定链接。
- 默认 project 可从 cwd/`TB_PROJECT` 推断；`-p` 仍为最高优先级。

### Verified

- `tb doctor` 16/16；构建/清理/脚手架/VS Code/烧录/调试 server + gdb attach 均
  在本机实测；`tb new` 临时工程可构建且不再污染 SDK。详见
  `docs/verification-log.md`。
- 明确未验证项：真实串口控制台文本、`--keepalive` 从零启动、VS Code
  `cortex-debug` 完整流程、其他 SDK 示例与双核工程。

### Known noise

- pyOCD 的 SVD 解析异常、`AP#2` WAIT ACK 与 `Invalid coresight component`
  警告仍会出现，但不阻止当前连接/烧录；根因未定位。

## 0.1.0 — 2026-10-09 / 2026-12-16（前序工作）

- 初始 macOS 工作区：Arm GNU Toolchain 15.3.1、`.venv`（SCons 4.11.1、
  pyOCD 0.45.1）、Blink 示例的 SConstruct/rtconfig 适配。
- `scripts/setup.sh`、`build.sh`、`clean.sh`、`flash.sh`、`debug.sh`：
  强制 `--target`、pack 路径、探针预检。
- 发现并记录 RA4M2 CMSIS-DAP 探针约 11 秒掉线；验证打开虚拟串口可保持在线，
  脚本 `hold-titanboard-serial.py`。
- 复制并验证 `Titan_basic_key_irq`、`Titan_basic_buzzer`（含 `key_callback`
  签名修复、`buzzer_test` 命令名修正）。
- 建立 `docs/macOS-development.md` 与故障记录模板。
