# Agent 接力指南（TitanBoard macOS 工具链）

> 最后更新：v0.3.4 文档同步（历史硬件记录日期见验证日志）
> 当前工具链版本：**0.3.4**（`tools/macos/tb --version`）
> 详细证据：[verification-log.md](verification-log.md)
>
> 本机临时状态（绝对路径、当前探针 UID、串口设备、保活 PID、当前板卡）不纳入 Git；
> 若存在 `docs/local-status.local.md`，请与本文件一起读。公开仓库只保留通用信息，
> 运行 `tools/macos/tb doctor` / `tools/macos/tb list` 可读取当前环境。

## 0. 先读什么

1. 根目录 [AGENTS.md](../AGENTS.md)（硬规则）。
2. 本文件（状态、待办、接力方式）。
3. [toolkit.md](toolkit.md)（命令与实现约定）。
4. [verification-log.md](verification-log.md) 的最新条目。
5. 涉及探针掉线/串口时再读 [macOS-development.md](macOS-development.md) 第 8、9 节。

## 1. 当前状态快照（通用）

- 工具链入口：`tools/macos/tb`（Python 实现位于 `tools/macos/tbtool/`）；旧 shell 脚本保留为兼容包装。
- 源码目录 `tools/macos/` 同时支持当前工作区布局（`projects/`、根 `config/`）和
  官方 SDK 布局（`project/`、`tools/macos/config/`）；`scripts/tb`、`scripts/*.sh`
  只是兼容包装。`tools/macos/README*.md` 可随 PR 提交。
- 当前工程列表、SDK/pack 路径、探针与串口状态：以运行 `tools/macos/tb list` /
  `tools/macos/tb doctor` 的结果为准（本机绝对路径和临时状态见
  `docs/local-status.local.md`，若存在）。
- 已验证能力：doctor（17/17）/ list / targets / setup / new（Titan_template）/ build / clean /
  vscode / flash（含 `--probe` 与 `-u`）/ GDB server + arm-none-eabi-gdb attach & detach /
  自测 **97 项**（v0.3.4 隔离工作区硬件无关自测：96 通过 + 1 项因未配置 SDK_ROOT
  跳过；未做真实板卡/烧录/双板验证）。v0.2.1 的探针身份校验、pyOCD 白名单、`--probe`、安全位置参数与
  clean 失败保护已回归测试；v0.3.0 的 `--probe`→USB 串口映射（保活/串口选择）与
  双布局支持已回归测试，并在本地 SDK 构造的官方布局暂存目录中完成测试、doctor、
  setup/new/build、clean 预演与一次硬件烧录（复用既有保活进程）。
- 2026-12-16 夜间补测：在官方 `main`（`fb9aecf`）真实稀疏克隆上验证了 70 项测试（当时）、
  doctor（在线时 17/17）、setup、先 setup 后 new、Blink 构建、clean 预演（3→3）与
  VS Code 路径。本地 SDK 1.0.0 的 12 个新增示例构建覆盖：7 通过、5 个源码/API 不匹配
  （[sdk-example-build-matrix.md](sdk-example-build-matrix.md)）。
- 23:40 开发板重新连接后补做硬件实测（详见 verification-log 顶部条目）：
  - 真实串口控制台首次捕获成功（boot banner、`msh >`、`help`、LED 日志）；
  - 官方 `main` 固件通过“复用保活”和“从零 `--keepalive`”两条路径烧录成功；
  - 未知串口占用者被真实拒绝（rc=2，未烧录）；
  - 官方 main 固件上 GDB server + gdb attach/detach 成功；
  - 运行中外部保活消失后，watcher 实测自动启动托管保活（串口/探针不掉线，GDB 仍可用）；
  - 探针离线时先启动 `tb flash --keepalive`、再插回 USB-DBG，实测自动打开串口并完成烧录；
  - `tb setup` 后 `tb doctor` 为 17 通过 / 0 警告 / 0 失败；当前仍由 `tb hold --probe`
    保持探针在线。
- 2026-12-17 00:00 用户授权安装 `marus25.cortex-debug` 1.12.1 后完成 VS Code 实测：
  根配置与工程配置均完成 preLaunchTask 构建 → session → `main`（main.c:5）→
  `hal_entry.c:44` 断点 → next 到第 45 行 → 结束。**默认 GDB 15.3.1 的
  `-break-insert` 会 SIGSEGV**；用本地 `TB_GDB_PATH` 指向 e2 studio 的 GDB 13.2
  后重新 `tb vscode` 可工作。详见 verification-log 顶部条目与开发手册第 7.3/20 节。
- 未验证：真实双板 TitanBoard；VS Code 真实 UI 的目标选择器点击与多探针选择；
  显示/网络/USB/NPU 等更多示例与完整双核/rpmsg 工作流；官方 `main` 的全部示例清单。
- 2026-12-16 审查发现并已修复（v0.2.1/v0.2.2）：pyOCD 参数目标覆盖、探针身份未校验、
  错误工程名回退默认工程、`clean` 失败后仍删除、`local.env` 的 `TB_PROJECT` 不生效、
  失效 SDK 链接漏检、VS Code 覆盖人工修改、任意串口占用者被当作保活、clean 预演
  仍删除文件、配置可扩大目标白名单、自测依赖预置工程、公开文件包含个人/设备信息。
  回归测试和硬件复测见 [verification-log.md](verification-log.md)。
- v0.3.0 已处理：源码迁入 `tools/macos/` 并兼容官方 SDK 布局；`--probe` 按 USB
  序列号匹配保活/串口；修复官方布局中先 `tb setup` 后 `tb new` 会把源工程 SDK
  链接解引用复制的问题；VS Code 路径按布局生成且旧配置可安全升级。
- v0.3.1 已处理（2026-12-17 审查）：`tb clean` 识别 `SCONSFLAGS` 预演参数；
  `tb build` 在 scons 前预检 SConstruct 适配，拒绝会写入共享 SDK 的未适配工程；
  `select_port()` 对带明确 USB 序列号的设备只做 UID 完全匹配（无序列号时的端口名
  回退已在 v0.3.2 取消）。当时自测 70 项；无 SDK 独立测试 69 通过 + 1 跳过。
- v0.3.2 已处理（2026-12-17 晚审查）：`tb clean` 仅在确认 scons 实际删除项目文件
  后才额外删除固件（`--help/--version` 查询保留固件）；build/clean 共用工程安全
  检查，拒绝改变工程目录/SConstruct 的 SCons 参数（含 `SCONSFLAGS`）并采用
  tokenize 检查有效 `variant_dir`（忽略注释）；无 USB 序列号时显式 `--probe`
  不再猜测端口，报错提示 `--port`，serial/hold 快速失败。当时自测 77 项；无 SDK 独立
  测试 76 通过 + 1 跳过。
- v0.3.3 已处理（2026-12-17 深夜扩展测试）：`tb clean -- <目标>` 局部清理保留
  `rtthread.*`；SCONSFLAGS 按 SCons 实际顺序先于 argv 解析（修复 `-- --` 隐藏 -C
  的绕过）并复用同一套工程/预演/目标检查；`tb hold` 无法确认 UID 时提示改用
  `tb serial --port <DEV>` 而非不支持的 `--port`。自测 82 项；无 SDK 独立测试
  81 通过 + 1 跳过。
- v0.3.4 已处理（隔离工作区硬件无关自测）：`tb clean` 不再把 `DEBUG=1` 等 SCons
  变量赋值（argv 或 `SCONSFLAGS`）误判为显式目标；字面 `--` 后的含 `=` token 仍按
  目标处理；显式保护 `-h/--help/-H/--help-options/-v/--version/--interactive/--interact/-q/--question`；
  确认的普通完整清理在 SCons 无对象可删时也幂等删除残留 `rtthread.*`。`tb serial`
  自动选择遇到多个候选串口时在打开/写入前立即失败并提示 `--probe <UID>` /
  `--port <DEV>`。自测 97 项（96 通过 + 1 跳过）；未做真实板卡/烧录/双板验证，独立测试有 SDK 时 97/97、无 SDK 时 96 通过 + 1 跳过。

## 2. 硬规则（违反会破坏交接）

1. **不改只读参考资料**：不修改/解压/复制覆盖
   `TitanBoard开发板资料` 里的 SDK、pack、zip。允许的例外仅是：确认某些文件是
   本工具链构建误生成后，清理这些生成物（`.o/.d/.a/.pyc`、`__pycache__`）。
   清理前先核对原始 zip/时间戳；清理后跑 `tb doctor`。
2. **构建产物不得写进 SDK**：`libraries/HAL_Drivers` 必须通过
   `variant_dir='build/libraries/HAL_Drivers'` 编译；环境必须有
   `PYTHONDONTWRITEBYTECODE=1`。不要回退这些适配。
3. **目标无默认值**：不得给 `--target` 设默认值，不得根据探针名/芯片名猜测目标，
   不得提供绕过白名单的开关。只能 `r7ka8p1jf` 或 `r7ka8p1kf`，以芯片丝印为准。
   只接受 `RA4M2 CMSIS-DAP Probe`；多探针必须 `--probe UID`。`tb debug` 的 pyOCD
   参数仅允许 `pyocd_runner.py` 白名单内选项，必须保持 `--no-config`、空脚本、
   固定 `-t/-u/--pack` 的注入；不要放宽以允许 `--config`、`-O`、`--cbuild-run`、
   `-t`、`-u`、`--script` 等。
4. **硬件操作前处理保活**：flash/debug 之前必须有已打开的虚拟串口，或显式
   `--keepalive`。不要删掉保活脚本/预检逻辑。
5. **不联网安装依赖**；不修改 `.venv/`、`toolchains/` 的版本，除非需求明确且
   已记录。
6. **测试不接触硬件**：`tools/macos/tests/` 不得烧录、不得 open 真实 `/dev/cu.usbmodem*`；
   串口相关测试使用伪终端。
7. **每个改动都要同步文档**（见第 5 节）。其他 agent 以文档为真源。
8. **不要提交临时产物**：临时工程、日志、`config/packs/`、`*.hex/*.elf` 等已被
   `.gitignore` 忽略或需删除。不要提交 `.venv/`、`toolchains/`。
9. **工程名和清理安全**：`build/clean/debug` 的首个位置参数只能作为工程名校验，
   不得让它回退到默认工程；`clean` 在 scons 失败时必须保留 `rtthread.*`。
   VS Code 生成文件带 SHA-256 哈希标记，不要绕过或删除该保护。

### 2.1 保活进程注意事项（通用）

- 如果当前有用于保持探针在线的串口保活进程，直接结束它后探针可能在约 11 秒内
  消失，通常需要物理重新插拔 USB-DBG 才能恢复。除非你准备好让用户重新插拔，或
  已验证替代进程能立刻接管串口，否则不要结束它。
- 如果确实要结束并用工具链接管：先启动一个新的 `tools/macos/tb serial` / `tb hold`
  并在它打印已打开后再结束旧进程，以尽量保持 USB 设备在线；操作后重新运行
  `tb doctor` 与 `pyocd list --no-config --probes`。这一接管流程本身尚未完整验证，
  谨慎执行并在验证日志中记录。
- 当前 PID、串口设备和板卡状态属于本机会话状态，应从 `tb doctor` 或本地状态文件
  查询，不应写死进脚本或公开文档。

## 3. 开始新会话时的标准动作

```bash
# 在仓库根目录执行
tools/macos/tb doctor
tools/macos/tb list
tools/macos/tb selftest
SDK_ROOT=<SDK 路径> bash tools/macos/tests/run-standalone.sh
ps aux | grep hold-titanboard-serial | grep -v grep
.venv/bin/pyocd list --no-config --probes
```

- 如果 `tb doctor` 报 `reference hygiene` 失败，先判断生成物来源再清理。
- 如果探针未列出但开发板已插上：先确认是否有串口保活（`tb doctor` 的 serial 项），
  再让用户重新插拔 USB-DBG。
- 跑完自测后再做你计划中的硬件操作。

## 4. 待办（按优先级）

v0.2.2 已处理：`clean --dry-run/-n` 不再删除产物、硬件固定目标列表不可通过配置
扩大、自测不再依赖预置工程、公开文档已脱敏。v0.3.0 已处理：官方 SDK `tools/macos`
布局支持与暂存验证、`--probe`→USB 串口映射（保活/串口）、先 setup 后 new 的
链接复制问题、VS Code 布局路径升级。v0.3.1 已处理：`SCONSFLAGS` 预演误删、
未适配工程 build 前阻断、串口 UID 严格匹配。v0.3.2 已处理：clean 的 help/version
误删、build/clean 共用工程安全与 SCons 参数绕过、注释 variant_dir、无序列号 UID
回退。v0.3.3 已处理：局部清理误删固件、SCONSFLAGS/argv 顺序绕过、`tb hold` 错误
提示。v0.3.4 已处理：SCons 变量赋值被误判为清理目标、无对象时残留固件无法幂等清理、
`tb serial` 多板歧义继续等待后可能向错误板卡发送。以下为仍需补测/增强的事项。

### P0：补齐全链路验证

剩余验证的逐步操作单见 [hardware-validation-runbook.md](hardware-validation-runbook.md)（当前只剩真实双板）。

1. **真实串口控制台日志（已完成 2026-12-16 23:40）**：停止旧 holder 后使用
   `tb serial --probe <UID> --send help` 捕获 boot banner、`msh >`、`help` 列表与
   LED 日志；官方 main 固件烧录后也捕获到 shell 输出。证据见 verification-log 顶部条目。
2. **`--keepalive` 从零启动/等待重新插入（已完成）**：停止所有 holder 后，
   `tb flash --keepalive` 启动托管保活、打开端口并完成官方 main 固件烧录（退出码 0）；
   探针完全离线时先启动命令再插回 USB-DBG，也实测成功（等待 300s 窗口内自动打开
   串口并烧录 workspace Blink）。命令结束后恢复持久 `tb hold --probe`。
3. **VS Code `cortex-debug`（已完成，GDB 13.2）**：cortex-debug 1.12.1 下，根配置与
   工程配置均完成 preLaunchTask 构建 → session → `main` → `hal_entry.c:44` 断点 →
   next → 结束。生成配置已加入工具路径与 pyOCD 启动正则；本地 `TB_GDB_PATH` 可指定
   可用 GDB。默认 GDB 15.3.1 的 `-break-insert` 崩溃见第 1 节；未在真实 UI 中点击
   目标选择器，也未验证多探针选择。
4. **多块 TitanBoard 硬件场景（仍待验证）**：验证两个以上 RA4M2 时 `--probe` 选择、
   `tb doctor` 的告警，以及 `--probe`/`tb hold --probe`/`tb serial --probe` 是否只
   绑定对应 USB 串口。串口映射逻辑已有单元测试与单板硬件验证；当前只有一块板。
5. **未知串口占用者与运行中接管（已完成真实验证）**：独立 Python 进程持有串口时，
   `tb flash --keepalive` 返回 2 并明确报未知 PID，未烧录；停止占用后恢复保活。
   在 `tb debug --keepalive` 运行期间终止外部 holder，watcher 约 1 秒内启动托管
   hold，串口/探针不掉线且 GDB attach/detach 仍成功（2026-12-16 23:47）。

### P1：扩大工程覆盖

6. 已在本地 SDK 1.0.0 上对 12 个新增示例做 `tb new` + build 覆盖，7 个通过、
   5 个因源码/SDK/FSP/RT-Thread 接口不一致失败；详见
   [sdk-example-build-matrix.md](sdk-example-build-matrix.md)。仍需补测显示/摄像头/
   网络/USB/NPU 等示例。
7. 双核/嵌套示例：已验证 `Titan_dual_core0` 可复制为独立工程并构建单镜像；
   `Titan_dual_core1` 与 rpmsg master/remote 的协同工作流未设计
   （`Titan_rpmsg_master` 当前因 `rt_thread_create` 入口类型失败）。
8. 示例构建覆盖表已完成：[sdk-example-build-matrix.md](sdk-example-build-matrix.md)。

### P2：工具链增强（先确认需求再动）

9. `tb serial` 与 `tb hold` 的互斥/接管更自动化（目前并发读会抢输出）。
10. `tb doctor --json` 的消费者或 CI 脚本。
11. 如需支持更多板卡/芯片目标，重新审查白名单、探针身份与 pack 解析，不得引入默认目标。

### v0.3.0 已完成：官方 SDK 内工具目录

- 源代码已从 `scripts/` 迁入 `tools/macos/`：`tb`、`tbtool/`、`env.sh`、
  `hold-titanboard-serial.py`、`pyocd_noop.py`、`tests/`、`config/local.env.example`；
  `scripts/tb` 与 `scripts/*.sh` 仅保留兼容转发。
- 工具自动区分两种布局：
  - 工作区布局：工程在 `projects/`，本地配置在仓库根 `config/local.env`；
  - 官方 SDK 布局：工程在 `project/`，本地配置在 `tools/macos/config/local.env`，
    `SDK_ROOT` 默认仓库根。
- `tb new` 不再把源工程由 setup 建立的 `rt-thread`/`libraries` 符号链接解引用复制；
  VS Code 任务与启动配置按布局生成相对路径，旧版未修改配置可自动升级。
- 新增可随 PR 提交的 [tools/macos/README.md](../tools/macos/README.md)、
  [tools/macos/README_zh.md](../tools/macos/README_zh.md)，以及
  [docs/macOS-development.md](macOS-development.md)。
- 已在本地 SDK 构造的官方布局暂存目录验证：测试当时 65 项、doctor 17/17、setup、
  new（先 setup 后 new）、build、clean `--dry-run`（3→3）、VS Code 路径、
  `tb flash --probe <UID> --keepalive`（复用既有保活），SDK 参考目录无产物。
- 官方 `main` 验证已完成：2026-12-16 夜间第三次克隆/稀疏检出成功，commit
  `fb9aecf`；已在该克隆的 `feat/macos-toolkit` 分支上验证测试、doctor（在线时
  17/17）、setup/new/build、clean 预演、VS Code 路径、官方 main 固件烧录（复用保活
  与从零 `--keepalive`）、真实串口控制台、未知占用者拒绝与 GDB attach/detach。
- 2026-12-17 已处理：VS Code launch 配置补 tool paths 与 pyOCD 启动正则；
  `TB_GDB_PATH` 可覆盖 GDB；VS Code cortex-debug 1.12.1 + GDB 13.2 完成根/工程
  断点/单步实测。默认 GDB 15.3.1 的断点崩溃记录为已知限制。
- 2026-12-17 v0.3.1（审查修复）：`tb clean` 识别 `SCONSFLAGS` 预演并保留固件；
  `tb build` 在 scons 前预检 SConstruct，未适配官方原始示例返回 2 且不写 SDK；
  `select_port()` 对带明确 USB 序列号的设备只做完整 UID 匹配。新增 5 项回归测试
  （65 → 70 项），真实 `SCONSFLAGS=-n` clean 3→3、临时官方布局原示例 build 被拒、
  已适配工程 build 返回 0。
- 2026-12-17 晚 v0.3.2（边界安全修复）：`tb clean` 仅在项目文件快照确认 scons
  实际清理后才删固件（`--help/--version` 保留）；build/clean 共用工程安全检查，
  拒绝 `-C/-f/-D/-u/-U` 等参数并排除注释中的 `variant_dir`；无 USB 序列号时
  `--probe` 报错提示 `--port`。新增 7 项回归测试（70 → 77 项），真实查询 3→3、
  真实正常 clean 3→0 后可重建、`-C` 构建拒绝、未适配官方示例 clean 被拒且对象保留。
- 2026-12-17 深夜 v0.3.3（扩展测试修复）：`tb clean -- <目标>` 局部清理保留固件
  （对象 72→71，固件 3→3，rebuild 恢复）；`SCONSFLAGS="-C …" tb build … -- --`
  与 clean 组合均返回 2；hold 提示改用 `tb serial --port`。新增 5 项回归测试
  （77 → 82 项）；无 SDK 独立测试 81 通过 + 1 跳过。
- v0.3.4（SCons 赋值/清理与串口歧义修复）：按 SCons 4.x 语义区分变量赋值与显式
  目标；查询/交互/预演/局部清理/失败保留固件，确认的普通完整清理幂等删除残留
  `rtthread.*`；`tb serial` 多板歧义在打开/写入前立即失败并提示 `--probe` / `--port`。
  新增 15 项回归测试（82 → 97 项）。仅在隔离工作区运行硬件无关自测（96 通过 + 1 跳过），
  未做真实板卡/烧录/双板验证；独立测试有 SDK 时 97/97、无 SDK 时 96 通过 + 1 跳过。
- 未完成：官方 PR 尚未实际推送/创建。用户 2026-12-17 选择**先保留本地分支/补丁**
  （暂不推送，也不继续硬件验证）；VS Code 已补测，单板可做的验证已全部完成，当前
  仅剩真实双板。剩余步骤见 [hardware-validation-runbook.md](hardware-validation-runbook.md)。
  本地分支与验证结果见 verification-log 的 2026-12-16/17 条目。

下一步（提交官方 PR）：

1. 官方 `main` 已于 2026-12-16 夜间成功稀疏克隆并验证（commit `fb9aecf`）。
2. 本地 PR 分支 `feat/macos-toolkit` 已提交 `b389edb`（工具与 README 整合）、
   `546c908`（硬件验证）、`c9e1423`（运行中接管验证）、`5b91b77`（等待重新插入验证）、
   `4538152`（VS Code 工具路径/启动正则/TB_GDB_PATH 修复）与 `eea4646`（v0.3.1 审查
   修复）；包含 `tools/macos/`、`docs/macOS-development.md`、
   `docs/sdk-example-build-matrix.md`，以及 `README.md`/`README_zh.md` 的 macOS 章节与
   目录树入口；保留 Windows/RTT Studio 流程。最新提交已在官方 main 克隆上跑过 82 项测试。
3. 验证用的 `.venv`、`toolchains` 链接与 `project/Blink` 测试工程已清理，
   `git status` 只含 PR 提交内容。
4. 剩余：按 [hardware-validation-runbook.md](hardware-validation-runbook.md) 完成
   真实双板验证，并待用户明确授权后再推送到 fork 并创建 PR；建议标题：
   `feat: add native macOS development toolkit for Titan Board (RA8P1)`。
   用户当前选择先保留本地分支/补丁，尚未授权推送/创建 PR；PR 分支后续提交需在
   推送前刷新。

## 5. 文档同步协议（强制）

每次行为/代码改动，至少检查并更新：

| 改动类型 | 必须更新 |
| --- | --- |
| 新增/修改命令、选项、退出码 | `README.md` 命令表、`docs/toolkit.md` 对应章节、`docs/verification-log.md` |
| 构建/烧录/调试流程或安全规则 | `README.md`、`docs/macOS-development.md` 相关章节、`AGENTS.md`（若为硬规则） |
| 新增验证结果/硬件现象 | `docs/verification-log.md`；必要时更新开发手册历史章节 |
| 当前状态、待办、环境注意事项 | 本文件顶部的日期与第 1/4 节 |
| 任何面向使用者的变化 | `CHANGELOG.md` 新条目 |
| 新工具链文件/架构变化 | `docs/toolkit.md` 的架构表、`README.md` 目录结构 |
| 新增 SDK/参考材料 | `docs/reference-materials.md` |

同步时请**如实标注**验证状态（已验证 / 部分验证 / 未验证），不要推测硬件结论。
日期均用 `YYYY-MM-DD`，时区说明为 Asia/Shanghai。

## 6. 常见操作与注意事项

- **构建**：`tools/macos/tb build -p <工程> -j8 -s`。从工程目录内可直接 `tb build`。
  若输出/链接出现 `undefined reference` 且路径包含别的工程，优先检查
  SConstruct 的 `variant_dir` 与 SDK 是否又被污染。
- **新增工程**：`tools/macos/tb new NAME --from EXAMPLE`。若需手工适配源码，记录在
  验证日志/开发手册。新增后如根 VS Code 工程选择列表没更新，执行 `tb vscode`
  （人工改过生成文件时才需要 `--force`）。
- **烧录**：`tools/macos/tb flash -p <工程> --target <jf|kf>`；固件默认 `rtthread.hex`，
  回退 `.elf`。始终看日志中的 SHA-256。只接受 RA4M2 探针；多板用
  `--probe <Unique ID>`。
- **调试**：`tools/macos/tb debug -p <工程> --target <jf|kf> -- --connect attach`；
  pyOCD 参数必须放在 `--` 之后且只允许白名单；`--config`、`-O`、`--script`、
  `-t`、`-u` 等会被拒绝。`pyocd.yaml`/`pyocd_user.py` 被注入的
  `--no-config`/空脚本屏蔽。
- **串口**：`tools/macos/tb serial`（Ctrl-] 退出）。`tb serial` 自身即保活，不要同时
  开 `tb hold` 抢输出。需要日志用 `--log`，自动化可用 `--duration`。
- **已知噪声**：pyOCD 的 SVD 解析 `AttributeError`、`AP#2 WAIT ACK`、
  `Invalid coresight component` 不阻止当前连接/烧录；SCons 导入旧 RT-Thread
  Python 工具时可能出现 `SyntaxWarning`。不要把"退出了 0"误写成"警告已解释"，
  根因仍未定位。
- **pyOCD gdbserver 默认行为**：GDB 客户端 detach 后 server 进程退出（未加
  `--persist`）。
- **macOS 工具**：工具链自身脚本通过 `tools/macos/tb` 优先使用工作区 `.venv` Python，
  其次 `tools/macos/.venv`，否则回退 `python3`；具体本机 Python 版本属于本地状态，
  不写入公开文档。
- **工程名**：严格校验，拼错不会回退默认工程；未指定工程时使用默认工程会打印
  警告。`scons` 参数有独立值时放在 `--` 后。
- **清理**：`scons -c` 失败时不会删除 `rtthread.*`；`--dry-run`/`-n` 等预演参数、
  `-h/--help/-H/--help-options/-v/--version/--interactive/--interact/-q/--question` 查询/交互请求、显式目标
  局部清理也不会删除；`DEBUG=1` 等 `SCONSFLAGS`/argv 变量赋值（字面 `--` 之前）不是
  目标，字面 `--` 后的含 `=` token 才是目标；确认的普通完整清理即使 SCons 无对象
  可删也会幂等删除残留 `rtthread.*`。不要改回“失败也删除”。`ALLOWED_TARGETS` 只能
  缩小 `tools/macos/tbtool/hardware.py` 的固定支持列表，不能扩大。
- **VS Code 配置**：标记包含生成文件 SHA-256；人工修改后 `tb vscode` 会跳过，
  只有 `--force` 覆盖。根 Debug 配置按工程固定，`preLaunchTask` 与工程匹配。
- **参考目录扫描**：`tb doctor` 只检查 `SDK_ROOT/libraries` 与
  `SDK_ROOT/rt-thread` 下的 `.o/.d/.a/.pyc`。如果你手工检查，可跑：
  `find "$SDK_ROOT/libraries" "$SDK_ROOT/rt-thread" -name '*.o' -o -name '*.pyc'`。

## 7. 文件地图（写入范围建议）

| 范围 | 内容 |
| --- | --- |
| `tools/macos/tb`、`tools/macos/tbtool/*`、`tools/macos/pyocd_noop.py` | 工具链实现 |
| `scripts/tb`、`scripts/*.sh`、`scripts/env.sh` | 旧路径兼容包装 |
| `tools/macos/hold-titanboard-serial.py`、`tools/macos/pyocd_noop.py` | 已验证保活与 pyOCD 空脚本 |
| `tools/macos/tests/*` | 不接触硬件的自测；`run-standalone.sh` 独立环境自测 |
| `tools/macos/README.md`、`README_zh.md`、`docs/macOS-development.md` | 可随官方 PR 提交的说明 |
| `docs/sdk-example-build-matrix.md` | 本地 SDK 1.0.0 示例构建覆盖与源码级阻塞记录 |
| `projects/*` | 工程、SConstruct 适配、生成配置 |
| `docs/*`、`README.md`、`AGENTS.md`、`CHANGELOG.md` | 文档真源 |
| `docs/local-status.local.md`、`config/local.env`、`tools/macos/config/local.env` | 本机状态/配置，**不提交**（已被忽略） |
| `.vscode/*`、`projects/*/.vscode/*` | 工具链生成（有标记文件） |
| `config/local.env`、`config/packs/`、`tools/macos/config/local.env`、`tools/macos/config/packs/`、`toolchains/`、`.venv/`、构建产物 | 不提交 |

生成物与源码的区分：`projects/*/.vscode/titanboard-toolkit.json` 是工具链生成标记；
`.vscode` 里的其他 JSON 由 `tb vscode` 管理。标记里含每个文件的 SHA-256；
手工修改后工具会保守跳过，`--force` 才会覆盖。不要绕过这个保护。

## 8. 接力完成时的检查清单

- [ ] `tools/macos/tb doctor` 无 fail（最好 0 warning）；`reference hygiene` 为 OK。
- [ ] `tools/macos/tb selftest` 全部通过。
- [ ] `SDK_ROOT=<SDK> bash tools/macos/tests/run-standalone.sh` 通过。
- [ ] 若改动布局/路径：在本地 SDK 构造的官方布局暂存目录中重跑测试与
      doctor/setup/new/build/clean 预演。
- [ ] 若有硬件变更：记录命令、退出码、探针/串口状态，区分已验证/部分验证/未验证。
- [ ] 已更新 `README.md`、`docs/toolkit.md`、`docs/verification-log.md`、
      `CHANGELOG.md`、`docs/macOS-development.md`、`tools/macos/README*.md`（如受影响），
      以及本文件的日期/状态/待办。
- [ ] 没有临时工程/日志/构建产物进入 Git；`git status` 符合预期。
- [ ] 没有遗留调试 server 或重复保活进程；保留的保活进程写进
      `docs/local-status.local.md`（不纳入公开仓库）。
- [ ] 若改动安全相关代码：`tb debug` 仍有 `--no-config`/空脚本/固定
      `-t/-u/--pack`，`tb flash` 仍做 RA4M2 探针身份校验，`clean` 失败不删文件，
      VS Code 哈希保护仍生效。
