# 验证日志

按时间记录可复查的命令与结果。时间均为 Asia/Shanghai。历史硬件现象与排查细节见
[macOS-development.md](macOS-development.md)；本文件只保留结论与直接证据。

> 状态约定：**已验证** = 有实际命令输出/现场观察；**部分验证** = 只验证了链路的一部分；
> **未验证** = 尚无证据。不要用“文档写了”代替验证。
>
> 公开版本中，工作区/参考目录路径、探针 Unique ID、串口设备与临时 PID 已替换为
> `<workspace>`、`<reference-dir>`、`<board-uid>`、`<serial-port>`、`<keepalive-pid>`
> 等占位符；未脱敏的本机状态只保存在不纳入 Git 的 `docs/local-status.local.md`。
>
> 2026-12-16 v0.3.0 起工具源码迁入 `tools/macos/`；此前条目中的 `scripts/` 路径
> 是当时的记录，旧路径现由兼容包装保留。

---

## v0.3.4：SCons 赋值/清理修复与串口歧义快速失败

> 环境：隔离工作区（git worktree），**仅运行硬件无关自测**；本轮未接触真实板卡、
> 未烧录、未做真实双板验证，独立测试最终有 SDK 时 97/97、无 SDK 时 96 通过 + 1 跳过。
> 82 → 97 项测试（新增 15 项回归）。

### 1. `tb clean`：SCons 赋值/目标语义与幂等残留清理

- 审查复现：`DEBUG=1`（argv 或 `SCONSFLAGS`）被误判为显式清理目标，普通完整清理
  被当作局部清理而保留固件；SCons 已无对象可删时，旧快照门控导致残留
  `rtthread.hex/.bin/.elf/.map` 永远不被删除，重复 clean 结果相同。
- 修复：
  - `_scons_positional_args` 对齐 SCons 4.x `Main.py`：`SCONSFLAGS.split()` 先于
    argv；字面 `--` 之前的 `parser.largs` 中含 `=` 的 token 按变量赋值处理；字面
    `--` 之后的 token 即使含 `=` 也是显式目标；`tb` 自身的 `--` 分隔符先被移除。
  - 新增 `_scons_flags_info_or_interactive`，显式保护
    `-h/--help/-H/--help-options/-v/--version/--interactive/--interact/-q/--question`（仅选项区域，跳过带值
    选项参数；`-i` 为 ignore-errors，不作交互处理）。
  - `_cmd_clean` 保持共享 `_project_safety_issues` 预检与 `scons -c` 非零返回原样
    失败并保留固件；确认的普通完整清理（预检通过、rc=0、无预演/查询/交互/显式
    目标）无条件幂等删除 `rtthread.hex/.bin/.elf/.map`，包括 SCons 无对象可删时。
- 新增/更新回归测试：argv/`SCONSFLAGS` 赋值不是目标、字面 `--` 后含 `=` 是目标、
  无对象时幂等清理残留固件（重复 clean 不报错）、局部清理保留额外固件、SCons 失败
  保留固件、查询/交互/预演保留固件、共享工程安全检查不变。

### 2. `tb serial`：多板歧义立即失败

- 审查复现：自动选择检测到两个候选探针后打印歧义信息但继续等待；若另一块板消失，
  下一轮循环选中剩余板卡并打开/写入，可能把 `--send` 发到错误板卡。
- 修复：`_wait_for_port` 对 `select_port()` 的 ambiguous 错误立即抛
  `ToolkitError`（交互会话与 `--send` 都在 `os.open`/写入前失败），提示同时包含
  `--probe <UID>` 与 `--port <DEV>`；零设备继续等待，显式 `--port` 优先且不扫描，
  `--probe` 精确 UID 语义与未知序列号快速失败保持不变；移除失效的 `len(ports) > 1`
  分支。
- 新增回归测试：双板歧义立即失败（含 `--send` 与交互、`time.sleep` 未被调用）、
  两板变一板不打开/不写入、零设备等待后选择、显式 `--port` 绕过扫描、已知 UID
  选择与未知序列号快速失败。

### 3. 版本与测试汇总

| 项目 | 结果 |
| --- | --- |
| 版本 | `tbtool.__version__` / `tb --version` → `0.3.4` |
| 命令 | `python3 -m unittest discover -s tools/macos/tests -p test_toolkit.py` |
| 结果 | **97 项，96 通过，1 跳过**（未配置 SDK_ROOT 时跳过 SDK 检查） |
| 硬件/烧录/双板 | **未验证**（本轮未执行） |

---

最终复验：本机自测 97/97；独立包带 SDK 97/97、不带 SDK 96 通过 + 1 跳过；环境检查 17/17。官方 SDK 临时副本中实测两种 DEBUG=1 完整清理、残留固件二次清理、局部清理、预演和查询保护、跨工程拦截，SDK 构建残留为 0。真实双板仍待验证。

## 2026-12-17 23:40：v0.3.3 扩展测试修复——局部清理、SCONSFLAGS 顺序、hold 提示

> 环境：工作区布局，`tb 0.3.3`；本轮未烧录、未修改硬件；`tb doctor` 17/17。
> 77 → 82 项测试（新增 5 项回归）。破坏性测试在临时工程/目标范围内完成，
> 目标对象随后已重新构建恢复。

### 1. P1：局部清理不再误删整个固件

- 审查复现：`tb clean -p Blink -- build/board/ra8_it.o` 清掉一个对象文件，但工具
  因“快照有删除”继续删除全部 `rtthread.*`；原生 SCons 保留 3 个固件文件。
- 修复：`_cmd_clean` 在任何额外删除前解析显式 SCons 目标（含 `SCONSFLAGS`）；
  只要指定了目标，就视为局部清理并保留 `rtthread.*`。目标解析使用 SCons 选项元数据
  跳过 `-j 8`、`--jobs 8` 等选项值；只有无显式目标、且快照确认实际删除时才删除全部
  固件。原有 `--help/--version` 查询保护继续生效。
- 真实工作区验证：

  | 操作 | 结果 |
  | --- | --- |
  | 清理前 | 72 个 `.o`，`rtthread.*` 3 个 |
  | `tb clean -p Titan_basic_blink_led -- build/board/ra8_it.o` | 退出码 0；`.o` 71 个；固件 3 个；目标已删除 |
  | 随后 `tb build -p Titan_basic_blink_led -j8 -s` | 退出码 0；对象恢复，固件 3 个 |

  局部清理输出包含 `[clean] 检测到指定目标（局部清理）：build/board/ra8_it.o；保留 rtthread.* 文件。`
- 新增回归测试：`test_partial_clean_target_preserves_firmware`、
  `test_sconsflags_target_is_partial_clean`、`test_option_values_are_not_treated_as_targets`。

### 2. P2：SCONSFLAGS 与 argv 的解析顺序与 SCons 对齐

- 审查复现：`SCONSFLAGS="-C ../Titan_basic_blink_led" tb build -p Blink -- --`
  会实际编译另一个工程并污染共享 SDK；同样组合用于 clean 会清理共享对象。
- 根因：SCons 4.x 在 `SCons.Script.Main._exec_main` 中按
  `SCONSFLAGS.split() + sys.argv[1:]` 的顺序构造选项列表，环境参数先解析；旧
  Toolkit 先扫描 argv，遇到末尾 `--` 就提前停止，漏掉了环境中的 `-C`。
- 修复：`_scons_env_tokens` 使用与 SCons 一致的 `.split()`；
  `_scons_effective_tokens` 按 **SCONSFLAGS 在前、argv 在后** 组合；工程切换检查、
  dry-run 检查和目标解析全部复用它。`--` 只终止其后的选项。
- 真实命令验证：
  - `SCONSFLAGS="-C ../Titan_basic_blink_led" tools/macos/tb build -p Titan_basic_blink_led -- --`
    → 退出码 2，未调用 scons；
  - 同一组合的 `tb clean` → 退出码 2，未调用 scons；
  - 常规 `SCONSFLAGS=-C ...`、`-- -C ...`、`--directory`、`-f`、`-D`、`-u`、`-U`
    继续被拒绝（单元测试）。
- 新增回归测试：`ProjectScopeSafetyTest` 的 build/clean `-- --` + SCONSFLAGS 组合；
  `test_sconsflags_dry_run_precedes_argv_double_dash` 证明环境 `-n` 在 argv `--` 前
  解析时仍能保护固件。

### 3. P3：`tb hold` 不再建议不支持的 `--port`

- 审查复现：无法确认 USB 序列号时，错误信息笼统提示 `--port <DEV>`，但
  `tb hold --port /dev/xxx` 返回“参数不支持”。
- 修复：`select_port()` 的通用错误不再硬编码 `--port`，改由调用方补充命令相关建议：
  - `tb serial`：继续立即失败并提示 `--port <DEV>`；
  - `tb hold`：立即失败，输出“tb hold 不支持 --port；请改用 `tb serial --port <DEV>`（同时保活），或修复 USB 序列号后重试”；
  - keepalive（flash/debug）：提示改用 `tb serial --port <DEV>` 或修复 USB 序列号；
  - 未指定 `--probe` 的多串口 ambiguous：只建议 `--probe`。
- 验证：`HoldHintTest` 用伪探针数据运行 `hold-titanboard-serial.py` 的 `main`，
  确认退出码 1 且 stderr 同时包含 `tb hold 不支持 --port` 与 `tb serial --port`；
  `SerialWaitFailureTest` 与 keepalive 单元测试继续验证快速失败。
- 新增回归测试：`test_hold_reports_serial_port_hint_for_missing_serial`。

### 测试汇总

| 命令 | 结果 |
| --- | --- |
| `tools/macos/tb selftest` / `run-tests.sh` | **82 项通过** |
| `run-standalone.sh`（提供 `SDK_ROOT`） | **82 项通过** |
| `run-standalone.sh`（不提供 `SDK_ROOT`） | **81 项通过，1 项跳过** |
| `tb doctor` | **17 通过 / 0 警告 / 0 失败** |
| 真实局部清理 + rebuild | `.o` 72→71→恢复；固件 3→3 |
| 真实 `SCONSFLAGS=-C …` + `-- --` build/clean | 退出码 2，未调用 scons |
| `tb hold` 无序列号提示 | 退出码 1；提示 `tb serial --port <DEV>` |

本轮未提交/推送 PR；原始日志保存在本机 `.local-pr/evidence/v033/`（不纳入 Git）。

---

## 2026-12-17 23:00：v0.3.2 审查修复——clean 查询保护、工程安全检查统一、无序列号 UID 拒绝

> 环境：工作区布局，`tb 0.3.2`；本轮未烧录、未修改硬件；`tb doctor` 17/17。
> 70 → 77 项测试（新增 7 项回归）。所有破坏性复现均在临时目录。

### 1. `tb clean -- --help` / `--version` 不再删除固件

- 修复前复现（审查报告）：`tb clean -p Blink -- --help` 与 `--version` 返回 0，
  但 `rtthread.*` 从 3 变成 0；原生 SCons 保留文件。根因是 scons 返回 0 后工具
  无条件删除 `rtthread.*`，未确认清理是否实际发生。
- 修复：`_cmd_clean` 在 scons 运行前记录项目文件快照，返回 0 后比较删除集合；
  只有快照中出现实际删除时才额外删除 `rtthread.hex/.bin/.elf/.map`。没有删除
  发生（help/version 查询、已干净工程等）时打印说明并保留文件。
- 真实工作区验证（`Titan_basic_blink_led`，执行前 3 个 `rtthread.*`）：

  | 命令 | 退出码 | `rtthread.*` |
  | --- | ---: | ---: |
  | `tb clean -p Titan_basic_blink_led -- --help` | 0 | 3 → 3 |
  | `tb clean -p Titan_basic_blink_led -- --version` | 0 | 3 → 3 |
  | `SCONSFLAGS=--help tb clean -p Titan_basic_blink_led` | 0 | 3 → 3 |
  | `tb clean -p Titan_basic_blink_led`（正常清理） | 0 | 3 → 0 |
  | 随后 `tb build -p Titan_basic_blink_led -j8 -s` | 0 | 重新生成 3 个 |

  查询与正常清理输出均有明确信息；真实正常清理仍删除 `rtthread.elf/.hex/.map`
  与对象文件，重建成功。

### 2. build/clean 共用工程安全检查，封堵 SCons 参数绕过

- `build_preflight_issues()` 改为用 Python `tokenize` 查找活跃的
  `SConscript(HAL_Drivers)` 调用及其 `variant_dir='build/libraries/HAL_Drivers'`；
  注释中的 `variant_dir` 不再算数。build 与 clean 都调用同一个工程安全检查。
- build/clean 同时拒绝会改变实际工程目录/SConstruct 的选项：
  `-C/--directory`、`-f/--file/--makefile/--sconstruct`、`-D`、`-u/--up/--search-up`、
  `-U`，检查 argv 与 `SCONSFLAGS`（含 `-Cdir`、`--directory=dir` 和短选项组合）。
  命中时返回 2，不调用 scons。
- 真实命令验证：
  - `SCONSFLAGS="-C ../Titan_basic_buzzer" tools/macos/tb build -p Titan_basic_blink_led -j8 -s`
    → 退出码 2，提示“会改变实际工程目录或 SConstruct”；
  - `tools/macos/tb build -p Titan_basic_blink_led -- -C ../Titan_basic_buzzer`
    → 退出码 2；
  - 临时官方布局中的未适配原始 `Titan_basic_blink_led`（含预置 SDK 对象
    `libraries/HAL_Drivers/drv_common.o`）：`tb clean -p Titan_basic_blink_led`
    → 退出码 2，不调用 scons，`drv_common.o` 保留；
  - 注释 `variant_dir` 的适配工程：`_build` 与 `_clean` 均返回 2（单元测试）。
- 新增 `ProjectScopeSafetyTest`（4 项）覆盖 build/clean 参数绕过、未适配 clean、
  注释 `variant_dir`；原有 `BuildPreflightTest` 继续通过。

### 3. 无 USB 序列号时不再按端口名猜选

- `select_port()` 取消“无序列号设备按端口名子串回退”的逻辑。显式 `--probe` 且
  检测到无 USB 序列号设备、找不到 UID 完全匹配时，返回错误并提示 `--port <DEV>`。
  `tb serial` 的 `_wait_for_port` 对该错误立即抛 `ToolkitError`；`tb hold` 遇到该
  错误返回 1；keepalive 的 `_inspect_holders` 立即报错。
- 模拟（`ProbeSerial("", "/dev/cu.usbmodemABC12")` 等）：
  - 指定 `ABC12` / `ABC1231` → 不选中任何端口，错误信息包含 `--port`；
  - 有明确序列号 `ABC123` 的设备仍只与 `ABC123` 完整匹配；
  - 混合设备中存在 `ABC123` 完整匹配时仍能精确选中。
- 新增/更新测试：`test_select_serial_port_requires_exact_uid_when_serial_is_known`、
  `test_select_serial_port_by_probe_uid`、`test_wait_for_port_fails_fast_when_uid_cannot_be_confirmed`、
  `test_inspect_holders_rejects_unconfirmable_probe_uid`。

### 测试汇总

| 命令 | 结果 |
| --- | --- |
| `tools/macos/tb selftest` / `run-tests.sh` | **77 项通过** |
| `run-standalone.sh`（提供 `SDK_ROOT`） | **77 项通过** |
| `run-standalone.sh`（不提供 `SDK_ROOT`） | **76 项通过，1 项跳过** |
| 真实 `tb clean -- --help` / `--version` / `SCONSFLAGS=--help` | 3 → 3 |
| 真实正常 `tb clean` + `tb build` | 3 → 0 → 3 |
| `SCONSFLAGS=-C ...` / `-- -C ...` build | 退出码 2，未调用 scons |
| 临时官方布局未适配示例 clean | 退出码 2，SDK 对象保留 |

本轮未提交/推送 PR；原始日志保存在本机 `.local-pr/evidence/v032/`（不纳入 Git）。

---

## 2026-12-17 22:00：v0.3.1 审查修复——SCONSFLAGS 预演、构建前预检、UID 严格匹配

> 环境：工作区布局，工具链 `tb 0.3.1`。本轮**未烧录、未修改硬件**；开发板仍由既有
> `tb hold --probe` 保活，`tb doctor` 17/17。65 → 70 项测试（新增 5 项回归）。

### 1. `clean` 的 `SCONSFLAGS` 预演不再误删固件

- 修复前复现（审查报告）：`SCONSFLAGS=-n tools/macos/tb clean -p Blink` 会让
  `rtthread.*` 从 3 个变成 0 个；原生 SCons 保持 3 个。根因是 `_cmd_clean` 只用
  命令行参数调用 `_is_scons_dry_run()`，未检查环境变量 `SCONSFLAGS`。
- 修复：`_is_scons_dry_run(args, env)` 现在联合检查 argv 与 `SCONSFLAGS`；使用
  `shlex.split` 解析环境变量（失败时退回简单分词），覆盖 `-n`、`--dry-run`、
  `--just-print`、`--recon`、`--no-exec` 及 `-nQ` 这类短选项组合。
- 真实命令（v0.3.1）：

  ```text
  $ SCONSFLAGS=-n tools/macos/tb clean -p Titan_basic_blink_led
  rc=0   # before=3  after=3
  [clean] 检测到 scons 预演参数（如 -n/--dry-run，或 SCONSFLAGS），未删除 rtthread.* 文件。
  ```

  `rtthread.hex/.elf/.map` 保存；`SCONSFLAGS=-Q` 这种非预演变量仍按原逻辑清理
  （由单元测试覆盖）。
- 回归测试：`test_sconsflags_dry_run_preserves_firmware`（`-n`、`--dry-run`、
  `--just-print`、`--recon`、`--no-exec`、`-nQ`、`-Q --dry-run`）与
  `test_sconsflags_non_dry_run_still_removes_firmware`。

### 2. 直接构建未适配官方示例：构建前预检拒绝

- 修复前复现（审查报告）：`tb setup` 后直接 `tb build -p Titan_basic_blink_led`
  会写共享 SDK 的 `libraries/HAL_Drivers/drv_common.o` 等；`tb new` 创建的工程无此
  问题。根因是未适配 SConstruct 缺少 `variant_dir`，旧逻辑只在构建后警告。
- 修复：新增 `build_preflight_issues()`；`_cmd_build` 在解析工程后、`_ensure_links`
  和 scons 之前调用。若 SConstruct 未将 `HAL_Drivers` 重定向到
  `build/libraries/HAL_Drivers`，立即返回 **2**，不调用 scons。提示使用
  `tb new NAME --from <示例>` 创建适配后的副本（`tb new` 的 `adapt_build_files`
  不变）。
- 真实临时官方布局验证（使用 SDK 原始 `project/Titan_basic_blink_led` 的
  SConstruct/rtconfig + SDK 链接）：`tb build -p Titan_basic_blink_led -j8 -s`
  返回 2，输出 `[build] 拒绝构建：工程尚未完成 macOS 构建适配，未执行 scons。`；
  无 `libraries/HAL_Drivers/*.o` 或 `.d` 生成。
- 已适配工程对照：工作区 `Titan_basic_blink_led` 的
  `tb build -p Titan_basic_blink_led -j8 -s` 返回 0；`reference_artifacts(sdk)` 为 0；
  单元测试中已适配工程 `tb build` 返回 0 并调用 scons。
- 回归测试：`BuildPreflightTest.test_unadapted_project_is_rejected_before_scons`
  （断言 scons 日志不存在、未创建链接、错误含 variant_dir/tb new）与
  `test_adapted_project_is_built`（已适配工程调用 scons）。

### 3. 多板串口：有明确 USB 序列号时 UID 必须完整匹配

- 修复前（审查报告）：`select_port()` 在 UID 完全匹配失败后会退到端口名子串匹配，
  因此指定 `ABC12`/`ABC1231` 会选中序列号为 `ABC123` 的端口，甚至能向其发送指令。
- 修复：只有 `unique_id` 为空的设备（无 USB 序列号）才允许端口名子串回退；
  有明确序列号的设备只接受大小写不敏感的**完整** UID 匹配。pyOCD 探针选择
  （`select_titan_probe`）原本就是完整匹配，未改动。
- 模拟结果（`ProbeSerial("ABC123", "/dev/cu.usbmodemABC1231")`）：

  | 指定 UID | 结果 |
  | --- | --- |
  | `ABC123` | `/dev/cu.usbmodemABC1231` |
  | `ABC12` | 未选中（None） |
  | `ABC1231` | 未选中（None） |

  USB 序列号为空的设备仍保留端口名回退（单元测试覆盖）。
- 回归测试：`test_select_serial_port_requires_exact_uid_when_serial_is_known`。

### 本轮测试汇总

| 命令 | 结果 |
| --- | --- |
| `tools/macos/tb selftest` / `bash tools/macos/tests/run-tests.sh` | **70 项通过** |
| `run-standalone.sh`（提供 `SDK_ROOT`） | **70 项通过** |
| `run-standalone.sh`（不提供 `SDK_ROOT`） | **69 项通过，1 项跳过**（SDK 检查） |
| 真实工作区 `SCONSFLAGS=-n ... clean` | 退出码 0；`rtthread.*` 3 → 3 |
| 已适配工程 `tb build -p Titan_basic_blink_led -j8 -s` | 退出码 0；执行后 SDK 产物 0 |
| 临时官方布局原始示例 `tb build ...` | 退出码 2；未调用 scons；SDK 无 `.o/.d` |

本轮未提交 PR；用户要求暂时保留本地修复分支。原始命令日志保存在本机
`.local-pr/evidence/v031/`（不纳入 Git）。

---

## 2026-12-17 00:00–00:10：VS Code cortex-debug 实测、GDB 断点崩溃与 TB_GDB_PATH

### 环境与配置修复

- VS Code 1.149.0；在用户明确授权后安装 `marus25.cortex-debug` **1.12.1** 及其
  `mcu-debug.*` 依赖（联网安装仅限本次验证）。
- `tools/macos/tbtool/vscode.py` 生成配置时新增：
  - `serverpath`（工作区 `.venv/bin/pyocd`）、`gdbPath`、`armToolchainPath`（工作区
    `toolchains/arm-gnu-toolchain/bin`）；否则扩展会到 `PATH` 找工具，而本机 PATH 没有
    `arm-none-eabi-gdb`（`pyocd` 也只有系统旧版本）。
  - `overrideGDBServerStartedRegex` 设为 `GDB server (?:started|listening).*port`。
    cortex-debug 1.12.1 的内置匹配等待 `GDB server started on port`，但 pyOCD 0.45.1
    实际输出 `GDB server listening on port ...`；没有覆盖正则时会报
    `Failed to launch PyOCD GDB Server: Timeout`。
  - 可选本地配置 `TB_GDB_PATH`：非空时生成绝对 `gdbPath` 并以同目录作为
    `armToolchainPath`（实现与示例见 `config/local.env.example`）。
- 用临时 VS Code Extension Host 测试驱动验证（不保存用户设置；独立 user-data/extensions
  目录；通过 DAP tracker 记录 `setBreakpoints`/`threads`/`stackTrace` 响应）：
  - 根配置 `TitanBoard: Debug [Titan_basic_blink_led]` 与工程配置
    `TitanBoard: Debug (pyOCD)` 都执行了对应的 `preLaunchTask` 构建；
  - `startDebugging` 成功，约 5.7 秒内进入 session；`threads` 返回 1 个线程；
  - 初始停在 `main`（`ra_gen/main.c:5`）；`continue` 后命中 `src/hal_entry.c:44`
    的断点（`hal_entry`），`next` 后到第 45 行；`stopDebugging` 后 session 终止。
  - `${input:tbTarget}` 在自动化中解析为 `r7ka8p1kf`；没有在真实 UI 中点击
    pickString 选择器，也没有覆盖多探针时的 VS Code 选择。
- **GDB 15.3.1 的断点崩溃（环境限制）**：工作区 `toolchains/arm-gnu-toolchain` 的
  `arm-none-eabi-gdb`（GDB 16.3.90，Arm GNU Toolchain 15.3.1）在本项目 ELF 上执行
  `-break-insert` 会 `SIGSEGV`（退出 139；crash report 的栈顶为
  `code_breakpoint::code_breakpoint`，`EXC_BAD_ACCESS at 0x40`）。已复现：MI 与
  CLI 的 `break main`、相对/绝对/ASCII 路径、三个工程 ELF、加 `.gdb_index` 后均崩溃；
  同一 GDB 对小型 ASCII ARM ELF 可设断点，故不是 cortex-debug 或路径问题。
  VS Code 中表现为 session 可以启动，但在 `setBreakpoints` 阶段 GDB 崩溃、`threads`
  为空并收到 `GDB session ended unexpectedly ... SIGSEGV`。
- **可行 GDB**：本机 Renesas e2 studio 自带的 Arm GNU Toolchain 13.2.Rel1
  `arm-none-eabi-gdb`（GDB 13.2.90）可正常 `-break-insert`。在本地 `local.env` 设置
  `TB_GDB_PATH` 指向该 GDB 并重新运行 `tb vscode` 后，根配置与工程配置均完成
  “build → session → main → hal_entry.c:44 断点 → 下一步第 45 行 → 结束”，
  `tb` 生成的 launch.json 实际路径被测试使用（不是测试脚本覆盖）。本机用被忽略的
  `toolchains/arm-gnu-toolchain-13.2` 符号链接暴露该工具链，生成配置中为
  `${workspaceFolder}/toolchains/arm-gnu-toolchain-13.2/bin/arm-none-eabi-gdb`
  （工程级为 `../../toolchains/...`）。
- `tools/macos/tests/run-tests.sh` 在新增工具路径、启动正则与 TB_GDB_PATH 测试后为
  **65 项全部通过**；`run-standalone.sh` 同样 65 项通过。
- 原始 DAP/GDB server/结果日志保存在本机验证证据目录（不纳入 Git）。

仍未验证：在 VS Code UI 中手动点击目标选择器、多板时在 VS Code 里选择探针、真实
双板硬件。默认 GDB 15.3.1 的断点崩溃需用可用 GDB（`TB_GDB_PATH`）绕过，或等待
Arm 工具链修复。

---

## 2026-12-16：硬件恢复后的实测——真实串口、官方 main 固件烧录、keepalive 从零启动/等待重新插入、未知占用者、运行中保活接管（23:40–23:52）

### 环境恢复

- 23:40 用户重新连接 USB-DBG：`/dev/cu.usbmodem...` 出现，`tb doctor` **17 通过 / 0 警告 / 0 失败**，探针在线且串口未被占用。
- 这块板此前运行的是 v0.3.0 本地 SDK 官方布局暂存目录构建并烧录的固件（RGB flicker/Blink，
  build 时间 2026-12-16 15:21:21）；随后在官方 `main` 克隆中重新构建并烧录。
- 板卡当前在线状态只写本机 `docs/local-status.local.md`；公开条目使用 `<UID>`、`<serial-port>`、
  `<keepalive-pid>` 占位符。原始串口/GDB 日志保存在本机验证记录中（不纳入 Git）。

### 真实串口控制台（首次捕获到输出）

```bash
tools/macos/tb serial --probe <UID> --duration 15 --no-stdin \
    --log serial-console.log --send help
```

- 串口成功打开并保持探针在线；收到 **5,014 字节**真实板卡输出。
- 捕获到的控制台文本包含：

```text
 \ | /
- RT -     Thread Operating System
 / | \     5.1.0 build Dec 16 2026 15:21:21
 2006 - 2024 Copyright by RT-Thread team

Hello RT-Thread!
==================================================
This example project is an RGB flicker routine!
==================================================
...
msh >
help
RT-Thread shell commands:
pin              - pin [option]
...
reboot           - Reboot System
msh >
```

- 同时捕获到周期性 `[D/led] group: N | red led [ON/OFF] ...` 日志（含 ANSI 颜色码）。
- 发送 `help` 后收到完整 RT-Thread shell 命令列表与 `msh >` 提示符；这解决了此前
  “真实串口打开成功但收到 0 字节”的未验证项。
- 官方 `main` 固件烧录后再次执行 `tb serial --probe`，同样捕获到 `help` 响应、提示符与 LED
  日志（2,998 字节）；boot banner 未重复出现是因为打开串口时板卡已启动。

### 官方 `main` 固件上板与保活

1. **复用既有保活烧录**（官方 main 构建的 `project/Blink/rtthread.hex`）：
   - `tb flash -p Blink --target r7ka8p1kf --probe <UID> --keepalive`
   - keepalive 通过 UID 定位串口，识别并复用持久 `tb hold --probe` 进程；
   - pyOCD 退出码 0，固件 SHA-256
     `66015f607ec5014f759580dc87b2db7c2815e2a26fac8afe12f160ff1c210a16`。
2. **`--keepalive` 从零启动**（无任何既有 holder）：
   - 停止持久 holder 后（探针已枚举），立即执行同一条 `tb flash ... --keepalive`；
   - 日志显示启动托管保活并打开 `<serial-port>`（PID `<keepalive-pid>`），随后 pyOCD 退出码 0；
   - 命令结束后托管进程关闭。随后在该窗口内成功启动 `tb serial --probe` 并恢复持久
     `tb hold --probe`，板卡保持在线。
   - 边界：本次验证的是“探针已枚举、无 holder”的从零启动；“先启动 `--keepalive` 再等待
     用户重新插入 USB-DBG”的等待分支仍未实测。
3. **未知串口占用者拒绝**：
   - 用独立 Python 脚本（非 `hold-titanboard-serial.py`/`tb serial`）打开并持有串口；
   - `tb flash ... --keepalive` 立即返回 **2**：
     `tb: 串口被未知进程占用，无法确认它能否保持探针在线：PID ...。请关闭该进程，或改用 tb serial / tb hold。`
   - 未执行烧录；停止未知进程后成功恢复 `tb serial`/`tb hold`。
4. **GDB server + gdb CLI**（官方 main 固件）：
   - `tb debug -p Blink --target r7ka8p1kf --probe <UID> --keepalive -- --connect attach --port 3334`；
   - server 监听 3334；`arm-none-eabi-gdb` attach 后停在 `idle_thread_entry`（`rt-thread/src/idle.c:281`），
     `detach` 成功（gdb 退出码 0），server 进程随后退出。
   - VS Code `cortex-debug` 仍未验证：本机 VS Code 未安装 `marus25.cortex-debug` 扩展，
     按“不联网安装依赖”规则未安装。
5. **硬件环境诊断**：
   - 运行 `tb setup` 补齐 `Titan_basic_blink_led` 链接与 pack 链接后，`tb doctor` 为
     **17 通过 / 0 警告 / 0 失败**。
   - `tb serial --probe`、`tb hold --probe` 与 `tb flash/debug --probe --keepalive` 均按 UID
     操作了正确串口/探针；当前由 `tb hold --probe` 进程保持在线。
6. **运行中保活进程消失后的接管（23:47）**：
   - 启动 `tb debug -p Titan_basic_blink_led --target r7ka8p1kf --probe <UID> --keepalive
     -- --connect attach --port 3334`；初始日志确认复用已存在的外部
     `tb hold --probe`（PID `<keepalive-pid>`）。
   - 在 debug server 运行期间终止该外部 holder；约 1 秒内 watcher 输出
     `[keepalive] 检测到已识别的串口保活进程消失，尝试启动托管保活。`，并启动新的
     托管 hold（`--wait-timeout 30 --probe <UID>`）。
   - 串口与探针持续在线，没有掉线；随后 `arm-none-eabi-gdb` 再次 attach/detach 成功
     （停在 `rt_thread_defunct_dequeue`，`rt-thread/src/idle.c:174`；detach 退出码 0），
     debug server 正常退出。
   - 测试前已启动新的持久 `tb hold --probe`；debug server 退出后只剩该持久 holder，
     `tb doctor` 仍为 17 通过 / 0 警告 / 0 失败。
   - 结论：`--keepalive` 的“外部已知 holder 退出 -> 监视器自动启动托管保活”运行期
     分支已通过真实硬件验证。
7. **先启动 `--keepalive`、再等待重新插入探针（23:50–23:52）**：
   - 停止全部保活进程，由用户在测试中拔掉 USB-DBG；确认 `/dev/cu.usbmodem*` 不存在、
     `ioreg -p IOUSB` 无 RA4M2、`tb doctor` 为 15 通过 / 2 警告（serial/probe 离线）。
   - 启动 `tb flash -p Titan_basic_blink_led --target r7ka8p1kf --probe <UID>
     --keepalive --keepalive-timeout 300`，日志显示等待虚拟串口。
   - 用户重新插回 USB-DBG 后，托管保活自动打开 `<serial-port>`（PID `<keepalive-pid>`），
     选择 `<UID>` 探针并完成烧录（pyOCD 退出码 0，workspace Blink SHA-256
     `25d4cb0e7d3ac2e6430194591e3ba3962bff0ef37d80f0ecf8b9cc533ae45134`）。
   - 命令结束后托管进程关闭；随即启动新的持久 `tb hold --probe <UID>`，串口/探针保持
     在线，`tb doctor` 17 通过 / 0 警告 / 0 失败。
   - 结论：`--keepalive` 的等待重新插入分支已通过真实硬件验证（成功等待、打开、烧录、
     清理与恢复保活）。

### 本轮仍未验证

- 真实双板 TitanBoard（`--probe` 在真实多板下的互不串扰）；只有一块板可用，仍由单元测试与
  单板 UID 映射覆盖。
- VS Code `cortex-debug` 完整流程（缺扩展，未联网安装）。
- 官方 `main` 的全部示例清单与其他外设示例（仅验证 `Titan_basic_blink_led`/`Blink`）。
- 实际 LED 视觉状态未由本轮记录（串口 LED 日志显示 RGB 组在轮转）。

---

## 2026-12-16：v0.3.0 后续验证——真实官方 `main`、示例构建矩阵、探针参数测试（23:28–23:40）

### 环境状态

- 23:30 检查：`tb doctor` 为 15 通过 / 2 警告；探针、虚拟串口、保活进程均不在线
  （`/dev/cu.usbmodem*` 不存在，`ioreg` 无 RA4M2）。本轮不进行任何硬件操作。
  （23:40 用户重新连接 USB-DBG 后补做了硬件验证，见本文件顶部条目。）
- 工作区：`git status` 干净，工具版本仍为 0.3.0。

### 自动化测试（62 项）

新增两项参数透传测试：
- `KeepaliveContextTest.test_spawn_hold_forwards_probe_uid`：托管保活启动命令带
  `--probe UID`；未指定时不带。
- `SerialCommandTest.test_serial_forwards_probe_uid`：`tb serial --probe UID` 将
  UID 传到串口监视器。

结果：

| 场景 | 结果 |
| --- | --- |
| `tools/macos/tb selftest`（工作区） | **62 项通过** |
| `SDK_ROOT=<SDK> bash tools/macos/tests/run-standalone.sh` | **62 项通过** |
| 无 `SDK_ROOT` 的 `run-standalone.sh` | **62 项通过**（1 项 SDK 检查 skipped） |

### 官方 `main` 真实克隆验证

前两次克隆/稀疏检出失败后，本轮第三次尝试成功：

- 命令：`git clone --depth 1 --filter=blob:none --sparse --branch main …`，随后
  `git sparse-checkout set project/Titan_basic_blink_led rt-thread libraries`。
- 克隆到 commit **`fb9aecf`**（`Add OpenMV project for Titan Board`）；本地稀疏
  检出包含 `project/Titan_basic_blink_led`、`rt-thread/`、`libraries/`。
- 新建分支 `feat/macos-toolkit`，复制当前 `tools/macos/`，创建
  `tools/macos/config/local.env`（仅设置 `PYOCD_PACK`），`SDK_ROOT` 由 SDK 布局
  自动默认为克隆根。`.venv`/`toolchains` 临时链接到本机工作区，未纳入 Git。
- 结果（2026-12-16 23:32 左右）：

| 命令 | 结果 |
| --- | --- |
| `bash tools/macos/tests/run-tests.sh` | **62 项通过** |
| `tools/macos/tb doctor --no-probe`（setup 前） | 12 通过 / 4 警告 / 0 失败（pack 链接、SDK links、VS Code、serial 为警告） |
| `tools/macos/tb setup` | 为 `project/Titan_basic_blink_led` 建立 SDK 链接与 `tools/macos/config/packs/` 链接 |
| `tools/macos/tb new Blink --from Titan_basic_blink_led` | 退出码 0；5 项构建文件适配全部应用；新工程链接与 `.vscode` 生成 |
| `tools/macos/tb build -p Blink -j8 -s` | 退出码 0；生成 `rtthread.elf` 等 |
| `tools/macos/tb clean -p Blink -- --dry-run` | 退出码 0；`rtthread.*` 3 → 3 |
| `tools/macos/tb doctor --no-probe`（setup 后） | 15 通过 / 1 警告 / 0 失败（仅 serial，因硬件离线） |
| VS Code 路径 | 根任务 `${workspaceFolder}/tools/macos/tb`；启动文件 `project/Blink/rtthread.elf`；pack `tools/macos/config/packs/...`；工程任务 `../../tools/macos/tb` |
| reference hygiene | 通过；`libraries/`、`rt-thread/` 无 `.o/.d/.a/.pyc` |

- 官方 `main` 的 `project/` 还包含本地 SDK 1.0.0 没有的工程（如 `Titan_Openmv`、
  `FAQ_page`）；本次稀疏检出未覆盖它们，也未在官方 `main` 上覆盖所有示例。
- 未在官方 `main` 上做硬件烧录（设备离线）。
- PR 本地分支 `feat/macos-toolkit` 已提交 **`b389edb`**（工具/README/文档）、
  **`546c908`**（硬件验证结果）、**`c9e1423`**、**`5b91b77`**、**`4538152`**（VS Code
  修复）、**`eea4646`**（v0.3.1 审查修复）、**`d8071b1`**（v0.3.2 边界安全修复）与
  **`b2281f4`**（v0.3.3 扩展测试修复）。含 `tools/macos/`、`docs/macOS-development.md`、
  `docs/sdk-example-build-matrix.md` 与根 `README.md`/`README_zh.md` 的 macOS 章节；
  验证用 `.venv`/`toolchains` 链接和 `project/Blink` 已清理，`git status` 干净。
  尚未推送/创建 PR（用户 2026-12-17 选择先保留本地分支/补丁）。

### SDK 示例构建覆盖（本地 SDK 1.0.0）

在临时工作区中执行 `tb new <NAME> --from <EXAMPLE> --no-vscode` 与
`tb build -p <NAME> -j8 -s`，覆盖 12 个新增示例：

- **构建通过（7）**：`Titan_template`、`Titan_driver_gpt`、`Titan_driver_rtc`、
  `Titan_driver_wdt`、`Titan_driver_rs485`、`Titan_driver_sdcard`、
  `Titan_dual_core/Titan_dual_core0`（单镜像）。
- **构建失败（5）**：`Titan_basic_key_irq`（`rt_pin_attach_irq` 回调类型）、
  `Titan_driver_adc`（`R_ADC_Close` 与 FSP 的 `R_ADC_B_Close` 不匹配）、
  `Titan_driver_iic_ist8310`（`rt_thread_create` 入口类型 + `atan2f` 声明）、
  `Titan_component_flash_fs`（hyperflash 的 FSP API/类型不匹配）、
  `Titan_mlc_rpmsg_lite/Titan_rpmsg_master`（`rt_thread_create` 入口类型）。
- 所有 12 个示例的 `tb new` 都成功；失败均发生在工程源码或 SDK/FSP/RT-Thread
  接口层，不是 macOS 构建系统适配失败。完整矩阵见
  [sdk-example-build-matrix.md](sdk-example-build-matrix.md)。
- 临时工作区构建后，SDK 参考目录无 `.o/.d/.a/.pyc` 产物。

### 仍未验证

- 硬件相关：真实双板、真实串口控制台、`--keepalive` 从零启动、VS Code
  `cortex-debug` 完整流程、官方 `main` 构建的固件上板。
- 其他显示/摄像头/网络/USB/NPU/Factory 示例；完整双核与 rpmsg 工作流。
- 官方 PR 的实际提交（本地分支与验证已完成，尚未推送/创建 PR）。

---

## 2026-12-16：工具链 v0.3.0 官方布局与多板保活（15:10–15:25）

### 触发

继续处理第二轮审查的遗留项：多板时 `--probe` 与 `--keepalive`/串口不匹配；
工具链尚未整理为官方 SDK 的 `tools/macos/` 目录；官方布局下需要独立验证。

### 实现与回归

- 工具源码迁入 `tools/macos/`，自动识别工作区布局（`projects/` + 根
  `config/local.env`）与官方 SDK 布局（`project/` +
  `tools/macos/config/local.env`，`SDK_ROOT` 默认仓库根）；`scripts/tb`、
  `scripts/env.sh`、`scripts/*.sh` 改为兼容包装。
- `tools/macos/tbtool/ports.py` 解析 ioreg 中每个 RA4M2 的 USB Serial Number 与
  `IOCalloutDevice`；`select_port()` 用探针 UID 选择串口。`--keepalive`、
  `tb hold --probe UID`、`tb serial --probe UID` 使用该映射；多串口且无 `--probe`
  时明确报 ambiguous。
- 发现并修复官方布局流程中的真实缺陷：先 `tb setup` 后 `tb new` 时，源工程中的
  `rt-thread`/`libraries` 符号链接被 `copytree` 解引用复制，导致新工程已有真实
  目录、`ensure_sdk_links` 报错。现复制时忽略这两个符号链接和 `.vscode`，
  新工程重新建立链接。
- 新增/调整测试：布局识别、SDK 布局配置与 `project/` 解析、官方布局 VS Code
  路径、`copy_example` 忽略 setup 链接、`select_port()`、目标端口占用过滤、
  `tb hold --probe` 参数转发、`_spawn_hold` 的 `--probe` 透传、`tb serial --probe`
  转发。自测由 53 增至 **62 项**。
- VS Code 生成命令/启动/资源路径按布局计算；旧版未修改配置（`scripts/tb` 路径）
  通过哈希校验后自动升级为 `tools/macos/tb`，工作区实测无需 `--force`。

### 自动化测试结果

| 场景 | 结果 |
| --- | --- |
| 工作区 `bash tools/macos/tests/run-tests.sh` | **62 项通过** |
| `SDK_ROOT=<SDK> bash tools/macos/tests/run-standalone.sh` | **62 项通过** |
| 无 `SDK_ROOT` 的 `run-standalone.sh` | **62 项通过**（1 项 SDK 检查 skipped） |
| `tools/macos/tb selftest`（工作区） | **62 项通过** |

### 官方布局暂存目录验证

官方 `main` 克隆两次因网络传输失败（`git clone --depth 1` 报 RPC failed/early EOF；
`--filter=blob:none --sparse` 只取到根文件，sparse checkout 600s 超时），因此当时使用
本地 SDK 构造**同等目录结构**进行验证（后续 23:28 条目中第三次重试成功并补充了
真实官方 `main` 验证）：

- `<stage>/tools/macos/`：复制当前工具源码；`<stage>/project/`：复制
  `Titan_basic_blink_led`；`<stage>/rt-thread`、`<stage>/libraries` 指向本地只读 SDK；
  本地配置位于 `tools/macos/config/local.env`（仅设置 `PYOCD_PACK`）。
- 结果：
  - 测试：62 项通过；
  - `tb doctor`：17/17 通过，`reference hygiene` 通过；
  - `tb setup`：为 `project/Titan_basic_blink_led` 建立链接与
    `tools/macos/config/packs/` 链接；
  - `tb new Blink --from Titan_basic_blink_led`（**先 setup 后 new**）：退出码 0，
    新工程 `rt-thread`/`libraries` 为符号链接，`.vscode` 正常生成；
  - `tb build -p Blink -j8 -s`：退出码 0，生成 `rtthread.hex/.elf/.map`；
  - `tb clean -p Blink -- --dry-run`：退出码 0，`rtthread.*` 文件数 3 → 3；
  - VS Code 路径：根任务命令 `${workspaceFolder}/tools/macos/tb`，启动可执行文件
    `project/Blink/rtthread.elf`，cmsisPack 指向
    `tools/macos/config/packs/...`；工程级任务命令
    `${workspaceFolder}/../../tools/macos/tb`；
  - SDK 参考目录无 `.o/.d/.a/.pyc`。

### 硬件验证（单板 + 探针 UID 绑定）

- `scan_probe_serials()` 在真实板卡上返回 USB Serial Number 与虚拟串口映射；
  `tb hold --probe <UID> --duration 1` 成功打开对应串口。
- 从官方布局暂存目录执行：
  `tools/macos/tb flash -p Blink --target r7ka8p1kf --probe <UID> --keepalive`：
  - keepalive 依据 UID 选择端口，并识别、复用当时已存在的保活进程；
  - pyOCD 退出码 0，完成擦除/写入；
  - 本次没有终止/重启既有保活进程，板卡继续运行 Blink。
- 真实双板硬件未验证；多板行为目前由 `select_port()`/`_inspect_holders()` 单元
  测试与单板 UID 映射硬件验证覆盖。

### 仍未验证

- 官方 `main` 完整克隆与构建（后于 23:28 条目补齐）、实际提交 PR；
- 真实双板 TitanBoard、未知串口占用进程的真实拒绝；
- 真实串口控制台日志、`--keepalive` 从零启动/监视器接管；
- VS Code `cortex-debug` 完整流程、其他示例模板、双核工程。

---

## 2026-12-16：工具链 v0.2.2 可靠性修复（14:25–14:34）

### 触发

第二次代码审查确认 v0.2.1 的 P0/P1 修复有效，同时指出：
`clean -- --dry-run`/`-n` 仍删除固件、目标白名单可被配置扩大、自测依赖预置
Blink/Buzzer 工程、公开文件存在个人路径/真实探针 UID/临时 PID、以及多板保活限制。

### 自动化测试

- 工作区：`bash tests/run-tests.sh` **53 项全部通过**。
- 独立临时副本（`scripts/`、`tests/`、最小 `config/local.env`，另为编译提供
  `.venv/toolchains` 符号链接；**没有任何工程目录**）：53 项全部通过；随后
  `tb list --json` 返回空工程列表；
  `tb setup` 在空工程下只建立 pack 链接并提示；`tb new Blink --from
  Titan_basic_blink_led` 成功；`tb build -p Blink -j8 -s` 退出码 0 并生成 HEX；
  `tb clean -p Blink -- --dry-run` 退出码 0、`rtthread.*` 文件数 3 → 3；
  SDK 参考目录没有产生 `.o/.d/.a/.pyc`。
- 新增的 `bash tests/run-standalone.sh`：无 `SDK_ROOT` 时 53 项（1 skipped）；
  指定 `SDK_ROOT` 时 53 项全部通过。
- 回归测试覆盖：SCons 预演（`--dry-run`、`-n`）不删除；`SUPPORTED_TARGETS`
  不可被配置扩大；`config/local.env` 中的不支持目标被忽略；空工作区没有工程依赖。

### 真实工作区验证

| 命令 | 结果 |
| --- | --- |
| 真实 SCons：`scripts/tb clean -p Titan_basic_blink_led -- --dry-run` | 退出码 0；`rtthread.*` 文件数 3 → 3（工具未删除） |
| 真实 SCons：`scripts/tb clean -p Titan_basic_blink_led -n` | 退出码 0；`rtthread.*` 文件数 3 → 3（工具未删除） |
| `ALLOWED_TARGETS="r7ka8p1kf r7ka8p1af" scripts/tb targets` | 打印固定支持列表与当前允许的 `r7ka8p1kf`；告警并忽略 `r7ka8p1af`；退出码 0 |
| `scripts/tb doctor` | **17 通过，0 警告，0 失败**（新增 `targets` 检查） |
| `scripts/tb --version` | `tb 0.2.2` |

### 脱敏与本地状态

- 公开文档中的工作区/参考目录绝对路径、真实探针 UID、串口设备名和临时 PID
  已替换为占位符；`env.sh` 不再硬编码个人绝对路径；测试夹具使用假 UID。
- 本机绝对路径、当前探针 UID/串口/保活 PID/板卡固件哈希保存在
  `docs/local-status.local.md`，该文件被 `.gitignore` 忽略，不进入公开仓库。

### 本次没有做的事 / 仍未验证

- v0.2.2 没有修改固件或重新烧录；v0.2.1 的硬化 flash/debug 硬件证据仍然有效。
  本次仅运行了 `tb doctor`（读探针）、真实 SCons dry-run 与单元/假环境测试。
- 多板时 `--keepalive` 仍不能按 `--probe` 对应串口（自动定位 ambiguous），
  尚未实现。
- v0.3.0 的官方 SDK `tools/macos/` 目录迁移尚未实施；计划已写入接手指南。
- 真实串口控制台日志、VS Code `cortex-debug` 完整流程、其他示例模板与双核工程
  仍未验证。

---

## 2026-12-16：工具链 v0.2.1 安全/可靠性修复（13:33–13:46）

### 触发

2026-12-16 的代码审查报告指出 P0（pyOCD 参数覆盖目标、探针身份未校验、错误工程名
回退默认工程）与 P1（`local.env` 的 `TB_PROJECT`、失效 SDK 链接、VS Code 配置覆盖、
串口占用者被当作保活）/ P2（文档与时间参数）问题。审查环境当时未检测到虚拟串口；
本会话复测时开发板在线，因此同时完成了自动化与硬件复测。

### 自动化测试

- `bash tests/run-tests.sh`：**52 项全部通过**（6.9 秒）。
- 新增覆盖：假 pyOCD CLI 记录并断言 `--no-config`/空 `--script`/`-t`/`-u`/`--pack`；
  RA4M2 身份识别、仅其他探针拒绝、多探针 `--probe`；`--config`/`-O`/`--script`/
  `-t`/`-u`/`-c` 等参数的拒绝；未知工程位置参数不回退；`clean` 的 scons 失败不删文件；
  `local.env` 中 `TB_PROJECT`；SDK 断链/错链检测；VS Code 哈希保护与固定工程启动配置；
  `NaN`/`Inf` 时间参数拒绝；未知串口占用者拒绝、已识别占用者复用。

### 静态/CLI 安全路径验证

| 命令 | 结果 |
| --- | --- |
| `scripts/tb clean ThisProjectDoesNotExist` | 退出码 2，输出“找不到工程”；Blink 的 `rtthread.hex` mtime 未变 |
| `scripts/tb build ThisProjectDoesNotExist` | 退出码 2，输出“找不到工程” |
| `scripts/tb debug --target r7ka8p1kf -- --config evil.yaml` | 退出码 2，`不允许的 pyOCD 参数 --config` |
| `scripts/tb debug --target r7ka8p1kf --port 3334` | 退出码 2、argparse 报 unrecognized arguments（pyOCD 参数必须在 `--` 后） |
| `scripts/tb vscode --force` | 根与 3 个工程的配置写入；标记含 `files` SHA-256；根 3 个固定 Debug 配置匹配 3 个固定 build 任务 |
| `scripts/tb --version` | `tb 0.2.1` |

### 环境诊断

`scripts/tb doctor`：**16 通过，0 警告，0 失败**；探针项为
`Renesas RA4M2 CMSIS-DAP Probe [<board-uid>]`；`SDK links` 通过
（现会检测断链/错链）；`reference hygiene` 通过。

### 硬件：硬化后的 flash（2026-12-16 13:38 / 13:45）

```bash
scripts/tb flash -p Titan_basic_blink_led --target r7ka8p1kf \
  --probe <board-uid> --keepalive
```

关键输出：

```text
[keepalive] 串口 <serial-port> 已由已识别的保活进程占用（PID <keepalive-pid> ...），复用并持续检查。
[flash] 探针：Renesas RA4M2 CMSIS-DAP Probe [<board-uid>]
[flash] 命令：... pyocd flash --no-config --script '.../scripts/pyocd_noop.py' --pack '.../Renesas.RA_DFP.6.1.0.pack' -t r7ka8p1kf -u <board-uid> '.../rtthread.hex'
0003925 I Erased 98304 bytes (3 sectors), programmed 81920 bytes (10 pages), identical 0 bytes (0 pages) at 25.45 kB/s [loader]
[flash] 完成（pyOCD 退出码 0）。
```

退出码 0；烧录后 `pyocd list --no-config --probes` 仍列出该 RA4M2 探针。

随后执行了真实 `tb clean` + `tb build`（均退出码 0），重建后的 Blink 固件
SHA-256 为 `25d4cb0e7d3ac2e6430194591e3ba3962bff0ef37d80f0ecf8b9cc533ae45134`
（同一源码重新构建的 SHA 与前次不同，说明构建不可复现）。13:45 用同一硬化命令
再次烧录该固件，退出码 0，输出
`Erased 98304 bytes (3 sectors), programmed 81920 bytes (10 pages)`；板卡与
主机上的 `rtthread.hex` 现在一致，探针仍在线。参考目录未产生 `.o/.pyc`。

### 硬件：硬化后的 debug + GDB（2026-12-16 13:39 左右）

```bash
scripts/tb debug -p Titan_basic_blink_led --target r7ka8p1kf \
  --probe <board-uid> --keepalive -- --connect attach --port 3334
```

`arm-none-eabi-gdb` 连接后 `monitor status` 为 `Core 0 (CPU0): Halted [Secure]`，
detach 成功；pyOCD 日志显示 `GDB server listening on port 3334`、客户端连接与断开；
随后 `pyocd commander --connect attach --command status` 读到
`Core 0 (CPU0): Running [Secure]`。调试进程结束后无遗留 gdbserver；探针仍在线。

### 本次仍未验证

- 真实板卡串口控制台文本（仍以旧保活进程占用端口；`tb serial` 代码由伪终端测试）。
- `--keepalive` 从零启动并等待插入、以及外部保活退出后监视器接管的真实硬件场景
  （本次仅验证复用已识别 PID <keepalive-pid> 的分支；拒绝未知占用者仅在单元测试覆盖）。
- 多块 TitanBoard 时的 `--probe` 真实选择；`tb doctor` 的多探针告警仅由单元输出覆盖。
- VS Code `cortex-debug` 的完整启动/断点/单步流程。
- `tb new` 非 `Titan_template` 示例与双核工程的构建/烧录。

### 当前状态（13:46）

- 工具链版本 0.2.1；自测 52 项通过；`tb doctor` 16/16 通过。
- 板卡运行 Blink 固件；探针在线；PID <keepalive-pid> 仍为已识别保活进程。公开/临时 PID
  仅在本次记录，不应写死。
- 审查发现的 P0/P1/P2 均已修复并补回归测试/文档。

---

## 2026-12-16：工具链 v0.2.0 会话（12:40–12:51）

### 环境

- 主机：macOS 27.2.1 / arm64。
- 工作区 Python/.venv：3.12.15；SCons 4.11.1；pyOCD 0.45.1。
- 工具链：Arm GNU Toolchain 15.3.1（20260627）。
- SDK：`sdk-bsp-ra8p1-titan-board-1.0.0`；pack：`Renesas.RA_DFP.6.1.0.pack`。
- 串口：`<serial-port>`；当时由 PID <keepalive-pid> 的
  `scripts/hold-titanboard-serial.py` 只读持有（该进程由前序会话在 12:25 启动）。
- 探针：`Renesas RA4M2 CMSIS-DAP Probe`，Unique ID `<board-uid>`。

### 通过项

| 时间 | 命令 | 结果 |
| --- | --- | --- |
| 12:44–12:50 | `scripts/tb doctor` | **16 通过，0 警告，0 失败**；末次运行包含 `reference hygiene: ok` |
| 12:45 | `scripts/tb targets` | `r7ka8p1jf`、`r7ka8p1kf` 均在 pack 中存在 |
| 12:45 | `scripts/tb list --sdk` | 3 个工作区工程、32 个 SDK 示例条目 |
| 12:46 | `scripts/tb setup` | 更新 3 个工程的 SDK 链接；创建 `config/packs/...` 链接 |
| 12:46 | `scripts/tb vscode --force` | 写入根 `.vscode` 及 3 个工程的 `.vscode` |
| 12:46 | `scripts/tb build -p Titan_basic_blink_led -j8 -s` | 退出码 0（增量 0.6s）；后续清理后重建成功 |
| 12:47 | `scripts/tb clean -p Titan_basic_blink_led` | `scons -c` 删除对象；再删除 `rtthread.hex/.map`；返回 0；随后重建成功 |
| 12:47–12:49 | `scripts/tb build`（buzzer、key_irq） | 修复 SConstruct 的 `variant_dir` 后均退出码 0 |
| 12:50 | `scripts/tb new Titan_smoke2` | 退出码 0；打印 5 项自动适配（含 `variant_dir`）；随后构建成功；已删除临时工程 |
| 12:51 | `scripts/tb flash -p Titan_basic_blink_led --target r7ka8p1kf --keepalive` | pyOCD 退出码 0；复用 PID <keepalive-pid> 的保活；见下方明文 |
| 12:49 | `scripts/tb debug ... -- --connect attach --port 3334` + GDB | **部分验证**：server 监听、GDB attach/detach、目标 detach 后 Running；见下方明文 |
| 12:50 | `scripts/tb serial --duration 4 --wait-timeout 5 --no-stdin --log ...` | 打开/定时退出成功（0 字节，见说明）；探针仍在 |
| 12:50 | `bash tests/run-tests.sh` | **26 项全部通过**（含伪终端串口读/日志测试） |

#### flash 明文（节选）

```text
[keepalive] 串口 <serial-port> 已由 PID <keepalive-pid> 占用，复用现有保活，不启动新进程。
[flash] 工程：Titan_basic_blink_led
[flash] 目标：r7ka8p1kf
[flash] 固件：.../projects/Titan_basic_blink_led/rtthread.hex
[flash] SHA-256：11561d057c2782a18467d729001e2f24772033918a2aedab8420dbd1da40c06f
0004019 I Erased 98304 bytes (3 sectors), programmed 81920 bytes (10 pages), identical 0 bytes (0 pages) at 25.29 kB/s [loader]
[flash] 完成（pyOCD 退出码 0）。
```

同一固件当天更早版本（SConstruct 尚未加入 `variant_dir`）的 SHA-256 为
`4e09653a89708aabd22e8645897056a8b5351e399407da23ccd035153ffe3ade`。加入
`variant_dir` 后重新构建，产物 SHA 改变；两次均烧录成功。旧 SHA 仅是历史记录。

#### debug 明文（节选）

```text
[debug] 命令：.../pyocd gdbserver --pack ... -t r7ka8p1kf --connect attach --port 3334
0000596 I GDB server listening on port 3334 (core 0) [gdbserver]
0008488 I Client 1 connected on port 3334 from remote address localhost:58050 [gdbserver]
0008625 I Client 1 disconnected from port 3334 [gdbserver]
```

`arm-none-eabi-gdb` 连接后输出：

```text
Core 0 (CPU0):  Halted [Secure]
* 1    Thread 1 (Thread) rt_defunct_execute () at rt-thread/src/idle.c:258
[Inferior 1 (Remote target) detached]
```

随后用 `pyocd commander ... --connect attach --command status` 检查：

```text
Core 0 (CPU0):  Running [Secure]
```

说明：客户端 detach 后 pyOCD gdbserver 进程退出（未加 `--persist`）。`tb debug` 的
VS Code `cortex-debug` 断点/单步流程未验证。目标是 attach 后再 detach，未烧录。

#### serial 说明

真实端口打开、日志创建、4 秒定时退出均成功，但收到 0 字节。原因是另一个保活进程
（PID <keepalive-pid>）同时持有该端口并持续读取；探针在测试后仍在线。串口读/写日志的
逻辑另由 `tests/` 中的伪终端测试覆盖。**真实板子的控制台文本仍未验证。**

### 发现并修复：SDK 参考目录被构建产物污染

- 症状：12:47 从 `projects/Titan_basic_buzzer` 执行构建时，链接器报大量
  `undefined reference`，且 DWARF 源文件路径指向已删除的临时工程
  `Titan_smoke_scratch`。
- 根因：工程 `libraries/` 是指向只读 SDK 的符号链接；SDK 的
  `libraries/HAL_Drivers/SConscript` 在工程 SConstruct 中直接调用、未设置
  `variant_dir`，SCons 把 `drv_common.o`、`drv_gpio.o` 等写进
  `SDK_ROOT/libraries/HAL_Drivers/`。于是多个工程会复用错误配置的对象文件。
  另外导入 `SDK_ROOT/rt-thread/tools/*.py` 时留下了 `__pycache__`。
- 取证：SDK 原始 zip 中没有这些 `.o` 与 `.pyc`；生成时间分别为 12:32（前序会话）
  和 12:47（本次临时工程构建）。
- 处置：
  1. 删除 `SDK_ROOT/libraries/HAL_Drivers/` 下 4 个生成的 `.o`，删除
     `SDK_ROOT/rt-thread/tools/__pycache__`。
  2. 为工作区 3 个工程 SConstruct 的 `HAL_Drivers` SConscript 调用增加
     `variant_dir='build/libraries/HAL_Drivers', duplicate=0`。
  3. `tb new` 自动补丁增加同一项；构建环境固定 `PYTHONDONTWRITEBYTECODE=1`。
  4. `tb doctor` 新增 `reference hygiene` 检查，并在 `tb build` 结束后扫描告警。
- 验证：修复后构建 blink、buzzer、key_irq 与临时新工程，SDK
  `libraries/`、`rt-thread/` 下未再出现 `.o/.d/.a/.pyc`；`tb doctor` 16/16 通过。
- 说明：本次只扫描并清理了 `libraries/` 与 `rt-thread/` 下的上述后缀和
  `__pycache__`；SDK 目录 mtime 因删除而更新，但未改动源码文件。

### 当前状态（12:51）

- 板上运行通过工具链烧录的 Blink 固件（`Titan_basic_blink_led/rtthread.hex`）。
  LED 的现场目视确认来自前序会话；本次未进行人工目视确认。
- 探针在线；串口由 PID <keepalive-pid> 的保活进程持有。该 PID 属于会话级临时状态，
  下次用 `ps` 确认；不要在不了解其作用时直接结束。
- 工作区 3 个工程：`Titan_basic_blink_led`、`Titan_basic_buzzer`、
  `Titan_basic_key_irq`。
- `tb` 版本 0.2.0。

### 本次未验证 / 待办

- 真实串口的控制台日志文本捕获（及启动日志是否可用）。
- `--keepalive` 在**没有已有保活进程**时自行启动并等待串口的硬件路径；
  本次只验证了复用已有进程的分支。逻辑由代码审查与既有 `hold` 脚本行为支撑。
- VS Code `cortex-debug` 的完整调试流程。
- `tb new` 生成的其他 SDK 示例（非 `Titan_template`）是否能直接构建；模板工程已验证。
- 修复 SConstruct 后对 key_irq / buzzer 的功能性重新烧录验证（构建已验证，源码未改）。

---

## 2026-12-16 前序开发会话（摘要，来源：开发手册第 9、14 节）

- 11:55–12:20 多次记录探针约 10.6–10.9 秒后从 USB 消失；换线、换直连端口、保持
  CMSIS-DAP 查询仍复现。
- 12:14 起验证：在设备出现后约 0.4 秒以只读方式打开虚拟串口，探针在 35 秒观察窗
  内在线；换轮插拔后 45 秒仍在线。脚本 `scripts/hold-titanboard-serial.py` 已验证。
- 12:12 前后，`pyocd commander --target r7ka8p1kf --connect attach ... status`
  读到 `CPU0: Running [Secure]`（RA8P1 目标连接成功；未独立读取芯片型号寄存器）。
- 12:20 前后通过 `scripts/flash.sh`（当时版本）烧录 Blink：pyOCD 退出码 0，
  擦除 98,304 字节、写入 81,920 字节；用户现场确认 RGB LED 周期变化。
- 按键中断示例：烧录成功；用户确认蓝灯闪烁、USER_KEY 切换绿灯。
- 蜂鸣器示例：烧录成功；在保活脚本运行时以 115200 8N1 发送 `buzzer_test`，
  用户确认听到旋律。此过程也验证了命令输入链路。
- 串口控制台文本当时未能解码为可用日志，仍待验证。

## 2026-10-09

首次记录 RA4M2 CMSIS-DAP 探针瞬态掉线（见开发手册第 9 节）。根因未确定；
已确认并非线缆/端口单一因素。
