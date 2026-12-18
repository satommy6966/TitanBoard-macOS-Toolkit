# TitanBoard macOS 工具链（`tools/macos/tb`）参考

本文描述工具链 v0.3.4 的实现与用法。历史硬件排查记录在
[macOS-development.md](macOS-development.md)，当前接力状态在
[agent-handoff.md](agent-handoff.md)，验证证据在
[verification-log.md](verification-log.md)。

## 1. 设计目标与硬规则

1. **只读参考目录**：`TitanBoard开发板资料` 只提供 SDK/pack；构建产物必须落在
   工作区工程的 `build/` 中（见第 10 节）。
2. **没有默认目标**：`flash` / `debug` 必须显式传入 `--target r7ka8p1jf` 或
   `--target r7ka8p1kf`；目标不在 `ALLOWED_TARGETS` 中一律拒绝。
3. **每个工程独立**：SDK 通过符号链接共享，但工程、构建产物、VS Code 配置互相独立。
4. **离线且无额外 Python 依赖**：`tools/macos/tbtool/` 只用 Python 标准库。
5. **双布局与旧入口兼容**：`tools/macos/` 同时支持独立工作区与官方 SDK
   布局；`scripts/tb`、`scripts/*.sh` 保留并委托给 `tools/macos/tb`。
6. **可重复、可检查**：所有命令重复执行不破坏既有人工文件；诊断命令只读。
7. **探针身份与参数白名单**：只使用 `RA4M2 CMSIS-DAP Probe`；`flash`/`debug`
   始终固定目标、pack、探针与空 pyOCD 用户脚本，配置文件和本地
   `pyocd_user.py` 不能改变这些值。
8. **不可回退的破坏性操作**：未知工程必须报错；`clean` 的 scons 失败必须
   阻止后续删除；人工修改的 VS Code 配置必须受保护。

## 2. 入口与环境

```text
tools/macos/tb (bash)  ->  <toolkit>/tbtool/cli.py（PYTHONPATH=<toolkit>）
```

- Python 解释器依次尝试 `tools/macos/.venv/bin/python`、工作区/仓库根
  `.venv/bin/python`，否则回退到 `python3`。
- `tools/macos/tb` 设置 `PYTHONPATH=<toolkit 目录>` 与 `PYTHONDONTWRITEBYTECODE=1`。
- 工具解析顺序（Python 中 `find_tool`）：工作区根与 `tools/macos` 下的
  `.venv/bin/`、`toolchains/arm-gnu-toolchain/bin/`，最后是 `PATH`。构建时把
  `RTT_EXEC_PATH` 设为 `arm-none-eabi-gcc` 所在目录。

### 2.0 布局识别

`tools/macos/env.sh` 根据工具位置和仓库结构选择布局：

| 布局 | 判定 | 工程目录 | 本地配置 | `SDK_ROOT` |
| --- | --- | --- | --- | --- |
| SDK 布局 | 工具在 `<sdk>/tools/macos/`，且 `<sdk>` 含 `rt-thread/`、`libraries/`、`project/` | `<sdk>/project/` | `tools/macos/config/local.env` | 默认 `<sdk>` |
| 工作区布局 | 其他位置（本仓库的 `tools/macos/`） | `<workspace>/projects/` | `<workspace>/config/local.env` | 必须显式配置 |

识别结果写入 `TB_LAYOUT`、`TB_PROJECTS_SUBDIR`、`TB_CONFIG_DIR`、`TB_TOOLKIT_DIR`；
Python 的 `Config` 提供 `projects_root`、`toolkit_relpath`、`config_relpath`，
供工程解析、pack 链接与 VS Code 路径生成使用。不得在命令中写死 `projects/` 或
`config/`。

### 2.1 配置来源

`tools/macos/env.sh` 是被读取的配置层：

| 变量 | 默认 / 说明 |
| --- | --- |
| `SDK_ROOT` | 工作区布局必填；SDK 布局默认仓库根；必须同时含 `rt-thread/` 与 `libraries/` |
| `TB_REFERENCE_DIR` | 原始资料目录；未设置时由 `SDK_ROOT` 父目录或工作区相邻的 `TitanBoard开发板资料` 推导，否则留空 |
| `PYOCD_PACK` | 默认 `<TB_REFERENCE_DIR>/PyOCD_0.2.9/packs/Renesas.RA_DFP.6.1.0.pack`；参考目录为空时需显式设置 |
| `ALLOWED_TARGETS` | 默认 `r7ka8p1jf r7ka8p1kf`；只能缩小 `tbtool/hardware.py` 中的固定支持列表 |
| `TB_DEFAULT_PROJECT` | 默认 `Titan_basic_blink_led` |
| `TB_PROJECT` | 工程选择变量；可来自环境变量或本地配置（两者都会被读取） |
| `TB_GDB_PATH` | 可选；给 `tb vscode` 生成 `gdbPath`/`armToolchainPath` 的可用 `arm-none-eabi-gdb` 路径（见第 9 节 GDB 15.3.1 限制） |

优先级：调用方已导出的值在脚本开始时作为默认保留；本地配置（路径随布局）被
source 后，其中显式赋值的键覆盖之前的默认值；最后计算 pack 默认路径。
`TB_REFERENCE_DIR` 在未显式设置时会根据 `SDK_ROOT` 推导。本地配置不纳入 Git；
官方布局示例见 `tools/macos/config/local.env.example`。

### 2.2 工程选择

优先级（从高到低）：

1. `-p/--project NAME` 或命令的位置参数（工程名，按命令语义解析）；
2. `TB_PROJECT`（环境变量或本地配置）；
3. 当前工作目录所属工程（`cwd` 在工程目录 `<name>/` 内）；
4. `TB_DEFAULT_PROJECT`（默认 `Titan_basic_blink_led`）。

工程只能是 `projects/`（工作区布局）或 `project/`（SDK 布局）的直接子目录，
且包含 `SConstruct`。不接受工程目录外路径或嵌套工程目录，避免误操作只读资料或
其他目录。

- 如果 `-p`、`TB_PROJECT`、当前目录都未确定工程，命令会使用默认工程并向
  stderr 打印警告。
- `build`/`clean`/`debug` 的第一个位置参数一律当作工程名并校验；拼错不会回退到
  默认工程。`scons` 参数里带独立取值的选项（如 `-j 8`）必须放在 `--` 之后；
  `-j8` 可直接写。

## 3. 命令参考

所有命令均支持 `-h/--help`。成功返回 0；参数/工具链错误通常返回 2（argparse
错误为 2）；`flash` 返回 pyOCD 退出码；`debug` 返回 pyOCD 退出码；串口中断返回
130。

### `tb doctor`

```bash
tools/macos/tb doctor
tools/macos/tb doctor --json
tools/macos/tb doctor --no-probe
```

只读检查以下项目：

- 主机与架构、Python 版本（要求 3.9+）；
- 本地配置（工作区布局 `config/local.env`；SDK 布局 `tools/macos/config/local.env`）
  是否存在；
- `SDK_ROOT` 及 `rt-thread/`、`libraries/`；
- `arm-none-eabi-gcc`（版本）、`arm-none-eabi-gdb`、`scons`、`pyocd`；
- `PYOCD_PACK` 是否存在并包含全部允许目标（读取 pack 内 `.pdsc`）；
- 目标配置：`ALLOWED_TARGETS` 是否只包含固定硬件支持列表中的目标；
- pack 稳定链接（位于当前布局的配置目录 `packs/` 下）；
- `reference hygiene`：SDK 参考目录中是否出现 `.o/.d/.a/.pyc`；
- 工程列表与 SDK 链接是否齐全（区分 missing / broken / wrong / file）；
- 根 VS Code 配置；
- RA4M2 虚拟串口是否出现、对应的 USB 序列号（即探针 UID）与当前占用 PID；
- `pyocd list --no-config --probes` 是否列出探针，并确认存在
  `RA4M2 CMSIS-DAP Probe`；只有其他探针或多个 RA4M2 探针时会给出警告。
  `--no-probe` 可跳过探针检查。

存在 `fail` 项时退出码为 1；仅有 `warn` 时仍返回 0。`--json` 输出包含
`workspace`、`sdk_root`、`pyocd_pack`、`allowed_targets`、`checks`。

### `tb list`

```bash
tools/macos/tb list
tools/macos/tb list --sdk
tools/macos/tb list --json
```

工作区列表列：`PROJECT / SDK / BUILD / VSCODE`。`--sdk` 额外列出 SDK
`project/` 下的示例，包括嵌套示例（如 `Titan_dual_core/Titan_dual_core0`），
可直接作为 `tb new --from` 的来源。

### `tb targets`

显示固定硬件支持列表、当前允许的目标（配置只能是它的子集）及 pack 是否包含它们。
不受支持的配置目标会被忽略并告警；没有允许目标、缺少 pack 或 pack 缺少目标时返回 1。

### `tb setup [PROJECT...]`

- 为每个指定工程（缺省为当前布局的全部工程）创建/更新 `rt-thread/` 与 `libraries/`
  符号链接，指向 `SDK_ROOT`；若目标已是真实目录则拒绝覆盖。
- 在配置目录的 `packs/` 下（工作区布局为 `config/packs/`，SDK 布局为
  `tools/macos/config/packs/`）创建/更新指向 `PYOCD_PACK` 的稳定链接，供 VS Code
  使用；该目录被忽略，但可由任何新机器上的 `tb setup` 重建。
- 不改写 SDK，不联网。

### `tb new NAME [--from EXAMPLE] [--no-vscode]`

来源默认 `Titan_template`；`EXAMPLE` 必须位于 `SDK_ROOT/project/` 下并含
`SConstruct`。拒绝已存在的工程名、`..`、路径分隔符等。

复制时忽略 `.git`、`.vscode`、`build/`、`.sconsign.dblite`、`__pycache__`、
常见构建产物，以及源工程中由 `tb setup` 创建的 `rt-thread`/`libraries` 符号链接
（避免把 SDK 内容解引用复制进新工程；新工程会重新建立链接）。
复制后执行第 10 节的 SConstruct/rtconfig 适配，随后建立 SDK 链接并生成
VS Code 配置（除 `--no-vscode`）。适配项列表会逐条打印；若仍有已知的未适配
模式，命令返回 1 便于拦截。源码层面的接口差异不会被自动修复，需按编译错误
处理（示例见开发手册第 14 节）。工程写入当前布局的工程目录：
`projects/<NAME>` 或 SDK 的 `project/<NAME>`。

### `tb build [-p NAME] [scons 参数...]`

- 构建前执行与 `clean` 共用的工程安全检查（退出码 2，**不会调用 scons**）：
  - SConstruct 必须包含有效的 `SConscript(HAL_Drivers)` 调用，并在该调用上设置
    `variant_dir='build/libraries/HAL_Drivers'`。检查使用 Python `tokenize`，
    **注释中的 `variant_dir` 不算数**。未适配时请用 `tb new NAME --from <示例>`
    创建适配后的副本（或按开发手册第 5 节手工适配）。
  - 拒绝会改变实际工程目录或 SConstruct 的 SCons 参数：`-C/--directory`、
    `-f/--file/--makefile/--sconstruct`、`-D`、`-u/--up/--search-up`、`-U`，
    同时检查 argv 与 `SCONSFLAGS`（含 `-Cdir`、`--directory=dir` 和短选项组合）。
    请改用 `-p` 选择工程。解析顺序与 SCons 4.x 一致：`SCONSFLAGS.split()` 先于
    argv，`--` 只终止它后面的选项。因此 argv 末尾的 `--` 不能隐藏
    `SCONSFLAGS` 中的 `-C` 等参数；预演检查也使用同一顺序。
- 检查 SDK 链接、scons、工具链；`RTT_EXEC_PATH` 指向工作区工具链。
- 其它参数原样传给 scons。支持 `-j8 -s`、`-- -j8` 等写法。没有 `-p` 时，
  第一个非选项参数会被当作工程名并严格校验；带独立取值的 scons 参数请放在
  `--` 之后。
- 构建结束后扫描 SDK 参考目录；若发现 `.o/.d/.a/.pyc`，打印警告，提示检查
  该工程 SConstruct 是否使用了 `variant_dir`（预检后的补充防线）。

### `tb clean [-p NAME]`

执行与 `build` 相同的工程安全检查后运行 `scons -c`；`scons -c` 返回非零时返回该
失败码并**不删除**任何文件。未适配的 SDK 原始示例会被拒绝（退出码 2，不调用
scons），避免删除共享 SDK 中已有的对象文件。找不到 scons 或 SDK 链接缺失/失效/
指向错误 SDK 时直接报错；未指定工程而使用默认工程时会打印警告。

- `-n`、`--dry-run`、`--just-print`、`--recon`、`--no-exec` 等 SCons 预演参数
  （命令行或 `SCONSFLAGS`，含短选项组合）不执行文件删除。
- 信息查询/交互请求显式保留固件：`-h/--help`、`-H/--help-options`、`-v/--version`、
  `--interactive`（命令行或 `SCONSFLAGS`）返回 0 并保留 `rtthread.*`，不再依赖
  “快照无删除”的偶然保护。
- **SCons 赋值与目标按 4.x 语义区分**：`SCONSFLAGS.split()` 先于 argv；字面 `--`
  之前的 `parser.largs` token 中含 `=` 的是变量赋值（如 `DEBUG=1`），不是清理目标；
  字面 `--` 之后的 token 即使含 `=` 也是显式目标。`tb` 自己的 `--` 分隔符会先被移除。
- **确认的普通完整清理幂等删除固件**：工程安全检查通过、`scons -c` 返回 0，且没有
  预演、信息/交互查询或显式目标时，视为普通完整清理；即使 SCons 已无对象可删（项目
  快照没有新增删除），也会删除残留的 `rtthread.hex/.bin/.elf/.map`。重复执行仍返回 0。
- **局部清理保留其他产物**：`tb clean -p NAME -- build/board/ra8_it.o` 只让 SCons
  清理指定目标；识别目标时会跳过 `-j 8`、`--jobs 8` 等选项值，并检查 `SCONSFLAGS`
  （目标写在 `SCONSFLAGS` 中也算）。此时不会额外删除 `rtthread.*`。
- 因此 `tb clean -p NAME -- --help`、`--version`、`--interactive` 或
  `SCONSFLAGS=--help` 等查询/交互参数，以及任意显式目标清理，都会保留 `rtthread.*`
  （返回 0 并给出说明）；`scons -c` 非零返回仍原样返回失败码并保留固件。

### `tb flash [-p NAME] --target T [--probe UID] [--firmware FILE] [--keepalive] [PROJECT] [FIRMWARE]`

- 必须先通过目标白名单校验。
- 固件优先级：`--firmware` > 位置参数中的文件 > 工程 `rtthread.hex` > `rtthread.elf`。
- 打印目标、pack、固件绝对路径、SHA-256、完整 pyOCD 命令。
- 执行前用 `pyocd list` 查找探针：只接受 `RA4M2 CMSIS-DAP Probe`；只连接其他
  探针时拒绝，**不会执行烧录**；连接多个 RA4M2 时必须用 `--probe <Unique ID>`。
- 命令形式：
  `pyocd flash --no-config --script <pyocd_noop.py> --pack <pack> -t <target> -u <uid> <firmware>`。
  始终忽略项目内 `pyocd.yaml`/`pyocd.yml` 与 `pyocd_user.py`。
- `--keepalive`：只复用已识别为 `hold-titanboard-serial.py` 或 `tb serial` 的
  串口占用进程；仅有未知进程占用时拒绝。没有占用时启动
  `tools/macos/hold-titanboard-serial.py --wait-timeout N` 后台进程，确认串口打开后
  继续，命令结束（含失败）时终止。`--keepalive-timeout` 默认 30 秒。
  指定 `--probe UID` 时，用 CMSIS-DAP 的 USB 序列号匹配虚拟串口，只检查/复用该
  探针对应的保活与占用；后台保活进程也带 `--probe UID`。设备已有明确 USB 序列号时
  必须**完全匹配** UID（大小写不敏感）；前缀/后缀不会通过端口名子串误选。
  设备没有 USB 序列号（unique_id 为空）时也**不再按端口名模糊匹配**：显式
  `--probe` 无法确认身份时返回错误，`tb serial` 立即失败并提示 `--port <DEV>`；
  `tb hold` 不支持 `--port`，会立即失败并提示改用 `tb serial --port <DEV>`
  （同时保活）或修复 USB 序列号；keepalive 路径也提示 `tb serial --port <DEV>`。
  多板未指定 `--probe` 时自动串口定位会明确报 ambiguous；`tb serial` 立即失败并提示
  `--probe <UID>` 或 `--port <DEV>`（`tb hold` 仍只支持 `--probe`，keepalive 路径会
  提示对应处理方式）。
- 位置参数消歧：已知工程名/路径 → 工程；以 `.hex/.elf/.bin` 结尾或已存在文件
  → 固件；其他孤立参数 → 工程（随后校验）。有歧义时用 `-p` / `--firmware`。

### `tb debug [-p NAME] --target T [--probe UID] [--keepalive] [-- pyOCD 参数...]`

- 与 `flash` 相同的目标白名单、pack、RA4M2 探针身份与 `--probe` 选择、
  `--keepalive` 逻辑。
- 命令形式：
  `pyocd gdbserver --no-config --script <pyocd_noop.py> --pack <pack> -t <target> -u <uid> [额外参数]`。
- **pyOCD 参数必须放在 `--` 之后**。仅允许安全白名单：连接/端口/频率/日志等
  （见 `tbtool/pyocd_runner.py`）。`-t/--target`、`--pack`、`--config`、
  `--no-config`、`--script`、`-O`、`-u/--uid/--probe`、`-j/--project/--dir`、
  `--cbuild-run`、`-c/--command`、`-da/--daparg`、未知选项及位置参数一律拒绝；
  短选项拼接（例如 `-tfoo`）也拒绝。常用：`-- --connect attach --port 3334`。
- 默认 GDB server 端口为 pyOCD 的默认 3333；`--connect attach` 避免连接时改变
  目标运行状态（实测 detach 后目标回到 Running）。
- pyOCD gdbserver 默认在 GDB 客户端 detach 后退出；需要保持可加 `--persist`。
- 当前已验证 v0.2.1 硬化后的 GDB server 启动与 `arm-none-eabi-gdb` attach/detach。
- VS Code `cortex-debug`（1.12.1）在 GDB 13.2 下已验证 build → session → main →
  断点 → next → 结束；launch 配置由 `tb vscode` 生成，包含工具路径与 pyOCD 启动正则。
  默认 GDB 15.3.1 的 `-break-insert` 会 SIGSEGV；用本地 `TB_GDB_PATH` 指向可用 GDB
  后重新 `tb vscode`（详见第 9 节与开发手册第 7.3/20 节）。

### `tb serial [选项]`

打开 RA4M2 虚拟串口并读写；打开本身即可让探针保持在线。

| 选项 | 说明 |
| --- | --- |
| `--port DEV` | 显式串口；缺省在 macOS 上按 USB `045b:201f` 的 RA4M2 I/O Registry 自动定位 |
| `--probe UID` | 按探针 UID（USB 序列号）选择对应虚拟串口；多板时使用；同时给 `--port` 时以 `--port` 为准 |
| `--baud N` | 默认 115200 |
| `--log FILE` | 追加写入收到的**原始字节** |
| `--duration N` | 串口打开后 N 秒自动退出（用于自动化） |
| `--wait-timeout N` | 等待串口出现的最长秒数；缺省无限等待 |
| `--no-stdin` | 不转发标准输入，只显示/记录 |
| `--send TEXT` | 打开约 0.4 秒后发送一行（自动追加 CRLF），可重复 |

- 自动选择（既无 `--port` 也无 `--probe`）检测到多个候选探针/串口时**立即失败**，
  不会等待后改用剩余板卡；交互终端与 `--send` 都在打开串口/写入前失败，错误信息
  同时提示 `--probe <UID>` 与 `--port <DEV>`。零设备时仍按 `--wait-timeout` 等待；
  显式 `--port` 优先且不扫描探针；`--probe` 按 USB 序列号精确匹配（无 USB 序列号
  且无法确认时立即提示 `--port`）。
- 串口配置为 115200 8N1，非阻塞读写；输入 raw，输出保留换行处理。
- 退出键为 **Ctrl-]**（0x1d）；Ctrl-C 等普通字节会发送给目标。
- 日志只记录板子返回的原始字节，不记录工具提示和发送内容。
- 不要与另一个正在读取的保活/终端并发抢同一串口输出；开启 `tb serial` 前先结束
  旧的保活进程。**`tb serial` 自身就是保活，不需要再同时跑 `tb hold`。**
- 自测使用伪终端验证了读、写日志、定时退出；真实板子的控制台日志文本仍待验证
  （原因之一是记录时另一个保活进程持有串口并消费了输出）。

### `tb hold [--probe UID] [--wait-timeout N] [--duration N]`

调用 `tools/macos/hold-titanboard-serial.py`：只读打开并持续读取丢弃收到的数据，
用于需要长期保持探针在线但不关心/不显示输出的场合。行为与 2026-10 已验证的
保活脚本一致，现在只把端口定位函数移到 `tbtool/ports.py`，脚本仍可通过
`runpy.run_path(... )['scan_ports']` 使用。`--probe UID` 会等待并只打开该探针的
串口；未指定时若出现多个 RA4M2 串口会明确失败（不再无限等待）。

`--keepalive` 的识别逻辑只把命令行为 `hold-titanboard-serial.py` 或
`tb serial` 的进程视为有效保活；其他占用串口的进程会被拒绝，而不是被当作
“已有保活”。运行期间还会持续检查这些进程是否仍存在，并在消失时尝试启动
托管保活，无法维持时发出警告。多板时通过 `--probe` 选择对应串口；没有 `--probe`
且存在多个 RA4M2 串口时会明确报 ambiguous。

### `tb vscode [PROJECT...] [--force]`

生成/更新：

- 根 `.vscode/tasks.json`、`launch.json`、`extensions.json`：通用任务通过
  选择框选工程与目标；另为每个工程生成固定的 `TitanBoard: build [NAME]` 任务。
- 根 `launch.json` 为每个工程生成固定的 `TitanBoard: Debug [NAME]` 配置，
  `preLaunchTask` 是同一工程的 `TitanBoard: build [NAME]`，从而 build 与 debug
  不会因为两次独立选择而选错工程；`executable` 为
  `<工程目录>/<name>/rtthread.elf`，`cmsisPack` 为
  `<配置目录>/packs/<pack 文件名>`。任务命令指向当前 `toolkit_relpath`（本仓库
  为 `tools/macos/tb`；SDK 布局同样为 `tools/macos/tb`）。
- 每个工程的 `.vscode/tasks.json`、`launch.json`（直接打开工程目录时使用）。
- 写入 `.vscode/titanboard-toolkit.json` 标记，包含每个生成文件的 SHA-256。
  若目标文件存在但无标记、标记来自旧版（无 `files` 哈希）、文件被人工修改或被
  删除，则默认跳过并在输出中说明；确认要覆盖时使用 `--force`。旧版工具生成且
  未被修改的配置（含 v0.2.x 的 `scripts/tb` 路径）会安全升级到新路径。
- SDK 示例自带的工程级 `.gitignore` 忽略 `/.vscode`；因此单工程配置通常是本机
  生成物，根 `.vscode/` 则纳入 Git。新克隆后如缺少，运行 `tb vscode`。
- `tb new` 会自动刷新新工程及其配置；新增工程后若根选择列表未更新，执行
  `tb vscode`（若根配置被人工修改，`tb new` 会保守跳过）。

### `tb selftest`

执行 `tools/macos/tests/run-tests.sh`。自测不烧录、不访问串口硬件（串口测试使用伪终端），
但会读取本机配置与真实 pack、并检查参考目录卫生；当前共 97 项（未配置 SDK_ROOT 时跳过 1 项 SDK 检查）。自测不要求
工作区预先存在 Blink/Buzzer 等工程（工程相关测试使用临时目录或假环境）。

## 4. 退出码与错误处理

- `ToolkitError` 被统一转为 `tb: <消息>` 输出到 stderr，返回 2。
- argparse 错误由 argparse 自行输出 usage，返回 2。
- `--version` 输出 `tb 0.3.4`。
- Ctrl-C 在工具自身处理时返回 130。
- `flash` 的 pyOCD 非零退出码会原样返回；成功后也打印 `[flash] 完成（pyOCD 退出码 0）`。
- `clean` 在 `scons -c` 失败时返回该非零码；其他 ToolkitError 返回 2。

## 5. 构建适配细节（必须保持）

每个工程 SConstruct 在 include SDK 驱动时必须是：

```python
objs.extend(SConscript(os.path.join(libraries_path_prefix, 'HAL_Drivers', 'SConscript'),
                       variant_dir='build/libraries/HAL_Drivers',
                       duplicate=0))
```

原因：SDK 的 `libraries/HAL_Drivers/SConscript` 若不指定 `variant_dir`，SCons
会把 `drv_common.o`、`drv_gpio.o` 等直接写到 `SDK_ROOT/libraries/HAL_Drivers/`。
由于该目录通过符号链接挂在工程中，这会污染只读参考目录，并让不同工程相互复用
错误配置的对象文件（典型症状是链接时出现未定义符号或
`Invalid coresight component` 等与 `ra_gen` 不匹配的错误）。

同时：

- 构建 env 必须设置 `PYTHONDONTWRITEBYTECODE=1`，否则导入
  `SDK_ROOT/rt-thread/tools/*.py` 会留下 `__pycache__`。
- `tb doctor` 的 `reference hygiene` 会在出现 `.o/.d/.a/.pyc` 时失败。
- 参考目录被污染时，先核实文件确实由构建产生（原始 SDK zip 内没有这些文件），
  再清理生成物；不要删 SDK 源码。

## 6. 自测与回归

```bash
tools/macos/tb selftest
# 或
bash tools/macos/tests/run-tests.sh
# 独立环境（不复制 projects/.venv/toolchains）
SDK_ROOT=<SDK 路径> bash tools/macos/tests/run-standalone.sh
```

测试覆盖（97 项）：配置加载与双布局识别（工作区 `projects/` / SDK `project/`、
SDK 布局配置路径与 `project/` 解析）、`local.env` 的 `TB_PROJECT`、硬件固定目标与
配置只可缩小、`clean --dry-run/-n` 与 `SCONSFLAGS` 预演不删除、
`-h/--help/-H/--help-options/-v/--version/--interactive/--interact/-q/--question` 查询/交互不删固件、
argv/`SCONSFLAGS` 的 `DEBUG=1` 等赋值不是目标而字面 `--` 后的含 `=` token 是目标、
无对象时普通完整清理仍幂等删除残留固件、
`-- <目标>` 局部清理保留固件与选项值识别、build/clean 共用工程安全检查
（拒绝 `-C`/`-f`/`-D`/`-u`/`-U` 与注释 `variant_dir` 绕过，含 SCONSFLAGS 优先 + `-- --` 顺序）、
工程解析/拒绝越界路径、SConstruct/rtconfig 补丁幂等、`copy_example` 不复制
setup 链接/`.vscode`、SDK 链接幂等与拒绝覆盖、
断链/错链检测、pack 设备解析、探针解析与 RA4M2 身份/多探针选择、
`--probe` 到 USB 串口的精确 UID 匹配（含拒绝前缀/后缀误匹配、无 USB 序列号时按命令给出 --port/tb serial 提示）与只检查目标端口占用、`tb serial` 多板歧义立即失败（含 `--send`/交互、两板变一板不打开/写入、零设备等待后选择、显式 `--port` 绕过扫描与已知 UID 选择）、`_spawn_hold` 与 `tb serial`
的 `--probe` 参数透传、`tb hold --probe` 命令构造、
假 pyOCD CLI 核对 `--no-config`/`--script`/`-t`/`-u`/`--pack` 及禁止项、
VS Code 生成/哈希保护/固定工程启动配置（含 SDK 布局路径）、
`clean` 失败保护与位置参数严格校验、CLI 安全失败路径、非有限时间参数拒绝、
串口伪终端读/日志。

`run-standalone.sh` 只复制 `tools/macos/` 工具文件与测试到临时目录并运行同一套测试；
提供 `SDK_ROOT` 时执行包含 SDK 检查的全部用例，不提供时仅跳过 SDK 相关用例。
新增行为请同时补测试与文档。测试不得接触真实开发板或执行烧录。

## 7. 架构与文件地图

| 文件 | 职责 |
| --- | --- |
| `tools/macos/tb` | bash 入口，选择 Python，设置 PYTHONPATH/PYTHONDONTWRITEBYTECODE |
| `tools/macos/tbtool/cli.py` | 命令分发与 build/clean/setup/new/list/targets/flash/debug/serial/hold/vscode/selftest |
| `tools/macos/tbtool/config.py` | 通过 source `env.sh` 读取配置 |
| `tools/macos/tbtool/projects.py` | 工程发现与解析 |
| `tools/macos/tbtool/setup.py` | SDK 链接与 pack 稳定链接 |
| `tools/macos/tbtool/scaffold.py` | 示例复制与 SConstruct/rtconfig 补丁 |
| `tools/macos/tbtool/probe.py` | `pyocd list` 解析、RA4M2 身份判断与 `--probe` 选择 |
| `tools/macos/tbtool/pyocd_runner.py` | pyOCD 安全参数白名单、固定参数注入与命令构造 |
| `tools/macos/pyocd_noop.py` | 注入给 pyOCD 的空用户脚本，屏蔽项目本地 `pyocd_user.py` |
| `tools/macos/tbtool/targets.py` | 目标白名单与 pack `.pdsc` 解析 |
| `tools/macos/tbtool/hardware.py` | 不可扩大的硬件支持目标列表与配置缩小逻辑 |
| `tools/macos/tbtool/ports.py` | RA4M2 虚拟串口定位与占用检测 |
| `tools/macos/tbtool/keepalive.py` | 已识别保活进程复用、临时后台保活与持续状态检查 |
| `tools/macos/tbtool/serial_tool.py` | 串口终端 |
| `tools/macos/tbtool/doctor.py` | 环境诊断 |
| `tools/macos/tbtool/vscode.py` | VS Code 生成 |
| `tools/macos/tbtool/hygiene.py` | 参考目录构建产物检测 |
| `tools/macos/env.sh` | 布局识别与配置解析（供 CLI 与手工 source） |
| `tools/macos/config/local.env.example` | 官方 SDK 布局的本地配置示例 |
| `tools/macos/README.md` / `README_zh.md` | 可随 PR 提交的工具自身说明 |
| `tools/macos/hold-titanboard-serial.py` | 已稳定的只读保活脚本 |
| `tools/macos/tests/` | 自测；`run-standalone.sh` 在无工程临时副本中运行同一套测试 |

## 8. 扩展指南

### 8.1 新增/修改命令

1. 在 `tools/macos/tbtool/cli.py` 实现 `_cmd_xxx` 并加入 `COMMANDS` 和 `GENERAL_HELP`。
2. 复用 `ToolkitError` 报错；保持只读诊断命令不写文件。
3. 更新本文件、README 命令表，必要时更新开发手册。
4. 为纯逻辑写单元测试；为安全失败路径写 CLI 子进程测试。
5. 在 `docs/verification-log.md` 记录验证证据；在 `CHANGELOG.md` 记录变更。

### 8.2 新增工程

推荐 `tools/macos/tb new NAME --from EXAMPLE`，不要手工复制后忘记补丁。若手工复制：
先 `tb setup NAME`，再确认 SConstruct 使用第 5 节的 `variant_dir`，并运行
`tb vscode`。工程名不能含空格/路径分隔符。

### 8.3 新增受保护的 SDK/资料文件

发现问题先判断是否属于"参考资料"或"构建产物"。只读资料（zip、SDK 源文件）不得
改；构建产物由工具链生成，应删除并修正生成路径。若需要新的目录只读约束，扩展
`hygiene.py`、`doctor.py`，同步文档与测试。

### 8.4 修改目标或 pack

- 修改 `ALLOWED_TARGETS` 前必须重新确认芯片批次与 pack 支持，且不要给
  `--target` 加默认值。需要新增受支持目标时修改 `hardware.py` 的
  `SUPPORTED_TARGETS`（配置不能扩大它），并同步 `ALLOWED_TARGETS` 默认值、测试和文档。
- 修改探针识别规则（`probe.is_titan_probe`）或 pyOCD 参数白名单前，必须保留
  “只接受 TitanBoard 探针、禁止 user config/script、固定 target/pack/probe”的
  安全约束，并补对应回归测试。
- 换 pack 后运行 `tb targets` 与 `tb doctor`，并在 `docs/` 记录；必要时更新
  工作区 `config/local.env.example` 或官方布局 `tools/macos/config/local.env.example` 注释。
- 目标/芯片不匹配可能损坏器件，文档和脚本中不得引入"自动猜目标"。

## 9. 已知限制（2026-12-17 v0.3.3 更新；v0.3.4 为隔离硬件无关自测，未做真实板卡/烧录/双板验证）

- VS Code `cortex-debug` 已验证（cortex-debug 1.12.1；用户授权安装扩展）：根配置与
  工程配置的 build → session → `main` → `hal_entry.c:44` 断点 → 下一步 45 行 → 结束
  均成功，但使用的是 GDB 13.2。**默认 Arm GNU Toolchain 15.3.1 的 GDB（16.3.90）**
  对本项目 ELF 执行 `-break-insert` 会 SIGSEGV（栈顶
  `code_breakpoint::code_breakpoint`），与 cortex-debug 和路径无关；`tb debug` 的
  attach/detach 不受影响。`tb vscode` 现生成 `serverpath`、`gdbPath`、
  `armToolchainPath` 与 pyOCD 0.45.1 启动正则；可在本地 `local.env` 设置
  `TB_GDB_PATH` 指向可用 GDB 后重新运行 `tb vscode`。
- 真实串口控制台已捕获（2026-12-16 23:40 起，boot banner、`msh >`、`help` 与
  LED 日志；官方 main 固件烧录后也捕获到 shell 输出）。早期 0 字节现象来自并发
  保活进程持续读取，停止旧 holder 后恢复正常。
- `--keepalive` 的“从零启动托管保活”有两种路径均已在真实硬件验证：
  (1) 探针已枚举、无 holder 时启动托管保活并完成官方 main 固件烧录；
  (2) 探针完全离线时先启动 `tb flash --keepalive --keepalive-timeout 300`，等待用户
     重新插回 USB-DBG 后自动打开串口并完成烧录。运行期外部 holder 消失后的 watcher
     接管也已于 2026-12-16 23:47 验证（debug 运行中终止外部 holder，watcher 自动
     启动托管保活，GDB attach/detach 仍成功）。
- 多板 `--probe` 到 USB 串口的映射已实现并有单元测试、单板硬件验证；真实双板
  硬件场景、仅连接其他探针时的真实拒绝仍未验证。未知串口占用者拒绝已在真实板卡
  上验证（独立 Python holder 导致 `tb flash --keepalive` 返回 2 且未烧录）。
- 官方 `main` 已通过稀疏克隆（commit `fb9aecf`）验证 82 项测试、doctor 17/17、
  setup/new/build、clean 预演、VS Code 路径、官方 main 固件烧录（复用保活与从零
  `--keepalive`）、真实串口控制台、未知占用者拒绝与 GDB attach/detach；稀疏检出
  只包含 `project/Titan_basic_blink_led`、`rt-thread/`、`libraries/`，未覆盖官方
  `main` 的全部示例。
- 官方 PR 所需的仓库根 README/文档链接整合已在本地官方克隆中准备，但尚未推送/
  创建 PR；当前提供 `tools/macos/README*.md`、`docs/macOS-development.md` 与
  `docs/sdk-example-build-matrix.md` 作为可提交内容。
- 非 TitanBoard 探针拒绝、pyOCD 配置/用户脚本屏蔽由命令构造与假 pyOCD 测试覆盖；
  真实多探针/旧固件兼容差异未测试。
- 本地 SDK 1.0.0 的示例构建覆盖见 [sdk-example-build-matrix.md](sdk-example-build-matrix.md)：
  12 个新增测试示例中 7 个可构建，5 个因 FSP/RT-Thread/源码接口不一致失败
  （不是 `tb new` 构建系统适配失败）；显示/网络/USB/NPU 等尚未覆盖。
- `Titan_dual_core`、`Titan_mlc_rpmsg_lite` 等嵌套示例可通过 `tb new --from NAME/sub`
  复制；`Titan_dual_core0` 单镜像可构建，但双核协同与 rpmsg master/remote 工作流
  尚未设计/验证。
- SDK 自带示例的源码级接口差异仍需人工修复；`tb new` 只负责构建系统适配。
- Python 依赖与 ARM 工具链需单独安装（`PATH`、仓库 `.venv` 或 `tools/macos/.venv`），
  工具本身不联网安装依赖。
