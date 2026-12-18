# TitanBoard macOS 开发工具链

在 **Apple Silicon macOS** 上开发 **RT-Thread + Renesas RA8P1 (TitanBoard)** 的统一工具链。
核心入口是 `tools/macos/tb`；实现位于 `tools/macos/tbtool/`。`scripts/tb` 以及原有的
`scripts/build.sh`、`flash.sh` 等保留为兼容包装。
本仓库只保存工程、脚本和文档，原始 SDK / 工具包位于外部只读参考目录，
由 `TB_REFERENCE_DIR` 指定，**保持只读**。

> **v0.3.4（SCons 赋值/清理与串口歧义修复）**：`tb clean` 不再把 `DEBUG=1` 等 SCons
> 变量赋值（argv 或 `SCONSFLAGS`）误判为显式目标；字面 `--` 后的含 `=` token 仍按目标
> 处理。查询/交互请求（`-h/--help/-H/--help-options/-v/--version/--interactive/--interact/-q/--question`）、
> 预演、局部清理与失败返回均保留 `rtthread.*`；确认的普通完整清理即使 SCons 已无对象
> 也会幂等删除残留固件。`tb serial` 自动选择遇到多个候选串口时立即失败（交互和
> `--send` 都在打开/写入前），并提示 `--probe <UID>` / `--port <DEV>`；零设备等待、
> 显式 `--port` 与精确 UID 语义不变。隔离硬件无关自测 97 项（96 通过 + 1 项因未配置 SDK_ROOT
> 跳过）；本轮未做真实板卡/烧录/双板验证。详见 [CHANGELOG](CHANGELOG.md) 0.3.4。
>
> 2026-12-17 深夜（**v0.3.3 局部清理/参数顺序/hold 提示修复**）：`tb clean ... -- <目标>`
> 只做局部清理并保留 `rtthread.*`；`SCONSFLAGS` 先于命令行按 SCons 实际顺序解析，
> 修复 `SCONSFLAGS="-C …" tb … -- --` 的绕过；`tb hold` 的串口提示不再建议不支持的
> `--port`，改为提示 `tb serial --port <DEV>`。自测 **82 项**通过；官方 PR 仍暂缓。
> 详见 [CHANGELOG](CHANGELOG.md) 0.3.3 与 [验证日志](docs/verification-log.md)。
>
> 2026-12-17 晚（**v0.3.2 边界安全修复**）：`tb clean` 只在确认 SCons 实际执行清理后
> 才额外删除 `rtthread.*`（`--help`/`--version` 查询不再误删固件）；`tb build` 与
> `tb clean` 共用工程安全检查，拒绝会改变实际工程目录/SConstruct 的 `-C`、`-f`、
> `-D`、`-u`、`-U` 等参数（包括 `SCONSFLAGS`），且只承认非注释的有效
> `variant_dir`；无法确认无 USB 序列号设备的 `--probe` 身份时拒绝选择并提示
> `--port <DEV>`。自测 **77 项**通过；官方 PR 仍暂缓。详见 [CHANGELOG](CHANGELOG.md)
> 0.3.2 与 [验证日志](docs/verification-log.md)。
>
> 2026-12-17（**v0.3.1 审查修复**）：`tb clean` 现在也识别 `SCONSFLAGS` 中的 SCons
> 预演参数；`tb build` 在调用 scons 前预检 SConstruct，未适配的官方原始示例会被
> 拒绝（退出码 2，请用 `tb new` 创建副本）；多板串口选择对带有明确 USB 序列号的
> 设备只做 UID 精确匹配。自测 **70 项**通过；官方 PR 仍暂缓。详见
> [CHANGELOG](CHANGELOG.md) 0.3.1 与 [验证日志](docs/verification-log.md)。
>
> 2026-12-16（**v0.3.0 官方布局与多板保活版**）：工具链已迁入 `tools/macos/`，支持
> 官方 SDK `tools/macos` 布局与独立工作区布局；`--probe` 现在会匹配对应 USB 串口，
> 用于保活与串口选择。`tb doctor` 17/17 通过；当时自测 **65 项**通过；在本地 SDK 构造的
> 官方布局中验证了 doctor/setup/new/build/dry-run/测试与一次硬件烧录；并在官方
> `main`（`fb9aecf`）真实稀疏克隆上完成测试、setup/new/build、clean 预演、固件烧录
> （复用保活、从零与等待重新插入三种 `--keepalive` 路径）、真实串口控制台、
> 未知占用者拒绝、运行中保活接管与 GDB attach/detach。
> VS Code `cortex-debug` 1.12.1 已用 GDB 13.2（`TB_GDB_PATH`）验证根/工程配置的
> 构建 → session → 断点 → 单步 → 结束；默认 GDB 15.3.1 的 `-break-insert` 会
> SIGSEGV，详见[开发手册](docs/macOS-development.md)第 7.3 节。
> 本地 SDK 1.0.0 的 12 个新增示例覆盖结果为 7 个可构建、5 个源码/API 不匹配
> （[示例矩阵](docs/sdk-example-build-matrix.md)）。真实双板硬件与更多示例/双核
> 工作流仍待补测。
> 逐条证据见 [docs/verification-log.md](docs/verification-log.md)。

## 快速开始

```bash
# 在仓库根目录执行

# 1) 本机配置（一次性；config/local.env 不纳入 Git）
cp config/local.env.example config/local.env
# 编辑 config/local.env，至少填写 SDK_ROOT

# 2) 检查环境 / 创建 SDK 与 pack 链接
tools/macos/tb doctor
tools/macos/tb setup

# 3) 查看工程 / 创建新工程
tools/macos/tb list
tools/macos/tb list --sdk
tools/macos/tb new MyProject --from Titan_template

# 4) 构建
tools/macos/tb build -p Titan_basic_blink_led -j8 -s

# 5) 串口与探针保活（本板必需，见下文）
tools/macos/tb serial          # Ctrl-] 退出；可加 --log serial.log

# 6) 另一个终端：烧录 / 调试
tools/macos/tb flash -p Titan_basic_blink_led --target r7ka8p1kf
tools/macos/tb debug -p Titan_basic_blink_led --target r7ka8p1kf -- --connect attach

# 7) 需要时再清理（会删除 rtthread.hex/.elf；不要放在烧录前）
tools/macos/tb clean -p Titan_basic_blink_led
```

**目标选择安全规则**：烧录和调试必须显式指定 `--target r7ka8p1jf` 或
`--target r7ka8p1kf`，**没有默认值**。请查看芯片丝印确认 JF/KF；选错目标可能损坏器件。
`ALLOWED_TARGETS` 只能缩小 `tools/macos/tbtool/hardware.py` 中的固定硬件支持列表，不能加入其他目标。
工具链只接受 TitanBoard 的 `RA4M2 CMSIS-DAP Probe`；连接其他调试探针时不会烧录/调试。
连接多块 TitanBoard 时用 `--probe <Unique ID>` 指定（UID 可从 `tb doctor` 或
`pyocd list --no-config --probes` 获取）。`--probe` 也会把 `--keepalive`、`tb serial --probe`
和 `tb hold --probe` 绑定到该探针对应的虚拟串口。

## 重要：探针保活

本板的 `RA4M2 CMSIS-DAP Probe` 在未打开虚拟串口时，会在插盘约 11 秒后从 USB
上消失。因此推荐的工作方式是：

- 终端 A：`tools/macos/tb serial`（串口终端，同时让探针在线）或 `tools/macos/tb hold`
  （只读打开并**读取丢弃**串口数据；不显示输出，也不能用于查看应用日志）。
- 终端 B：`tools/macos/tb flash` / `tools/macos/tb debug` / `tools/macos/tb build`。
- 只需要一次性操作时，可给烧录/调试加 `--keepalive`：工具临时在后台打开串口，
  操作结束后关闭。**命令结束后探针可能再次掉线；反复操作请使用持久 `tb serial` / `tb hold`。**
- 多块 TitanBoard 同时连接时请给 `flash`/`debug` 加 `--probe <UID>`；工具用探针 UID
  匹配 CMSIS-DAP 的 USB 序列号，只操作对应串口与探针。未给 `--probe` 时，自动串口
  定位遇到多个候选会立即因歧义报错（交互与 `--send` 都在打开/写入前失败），并提示
  `--probe <UID>` 或 `--port <DEV>`，不会等待后改用剩余板卡。

`tb serial` 的普通按键（包括 Ctrl-C）会发送给目标；退出用 **Ctrl-]**。

## 工具链命令

| 命令 | 用途 |
| --- | --- |
| `tb doctor [--json] [--no-probe]` | 检查主机、工具链、SDK、pack、工程链接、探针、串口 |
| `tb list [--sdk] [--json]` | 列出工作区工程；`--sdk` 同时列出可用 SDK 示例 |
| `tb targets` | 显示固定硬件支持列表、当前允许目标及 pack 是否包含它们 |
| `tb setup [PROJECT...]` | 为工程创建 `rt-thread/`、`libraries/` 符号链接；建立 pack 链接 |
| `tb new NAME [--from EXAMPLE] [--no-vscode]` | 从 SDK 示例复制工程并自动适配 macOS |
| `tb build [-p NAME] [-- scons 参数...]` | 构建前预检工程适配并拒绝改变工程目录/SConstruct 的参数；参数透传给 scons |
| `tb clean [-p NAME]` | 清理构建产物；`scons -c` 失败、预演、查询/交互（`-h/--help/-H/--help-options/-v/--version/--interactive/--interact/-q/--question`）或指定了局部清理目标时不删除 `rtthread.*`；确认的普通完整清理会幂等删除残留固件；SCons 变量赋值（含 `=`，不含字面 `--` 之后）不是目标；也做工程安全检查 |
| `tb flash [-p NAME] --target T [--probe UID] [--keepalive] [FIRMWARE]` | 安全烧录 |
| `tb debug [-p NAME] --target T [--probe UID] [--keepalive] [-- pyOCD 参数...]` | 启动 pyOCD GDB server |
| `tb serial [--port DEV] [--probe UID] [--log FILE] [--send TEXT] [--duration N]` | 串口终端（读写）并保活 |
| `tb hold [--probe UID] [--duration N] [--wait-timeout N]` | 只读打开虚拟串口，保持探针在线 |
| `tb vscode [PROJECT...] [--force]` | 生成/更新 VS Code 任务与启动配置 |
| `tb selftest` | 运行不访问硬件的自测（当前 97 项；无 SDK 时跳过 1 项 SDK 检查） |
| `tb <command> --help` | 查看单个命令的详细参数 |

旧入口 `scripts/tb` 与 `scripts/setup.sh`、`build.sh`、`clean.sh`、`flash.sh`、
`debug.sh`、`serial.sh` 现在都等价于 `tools/macos/tb <command>`，原有用法保持可用。

独立环境自测：`SDK_ROOT=<SDK 路径> bash tools/macos/tests/run-standalone.sh` 只把
工具链与测试复制到临时目录（不复制 `projects/`、`.venv/`、`toolchains/`），
用于确认测试不依赖预置工程。

### 工程选择规则

优先级：**`-p/--project` > `TB_PROJECT`（环境变量或 `config/local.env`） >
当前目录所在工程 > 默认工程**。
默认工程由 `TB_DEFAULT_PROJECT` 指定（当前 `Titan_basic_blink_led`）。
**误拼的工程名不会回退到默认工程**：`build`/`clean`/`debug` 的位置参数会被当作工程名
并严格校验；`flash` 的工程名/固件路径位置参数、`new` 的工程名也同样校验。
有歧义时请使用 `-p`。`scons` 参数中带独立取值的选项请放在 `--` 之后
（例如 `tb build -p NAME -- -j 8`；`-j8` 可直接写）。

`tb debug` 的 pyOCD 附加参数**必须放在 `--` 之后**，只允许白名单内的安全选项
（端口、`--connect`、频率、日志等）。工具始终注入 `--no-config` 与空的
`pyocd_user.py` 替代脚本，并固定 `-t`/`-u`/`--pack`；因此项目中的 `pyocd.yaml`、
`pyocd_user.py`、`--config`、`-O`、`--cbuild-run` 等都不能改变目标、pack 或探针。

### 从 SDK 创建新工程

```bash
tools/macos/tb new MyAdcDemo --from Titan_driver_adc
# 实际可用示例名以 `tb list --sdk` 为准
```

`tb new` 会复制 SDK `project/` 下的示例（默认 `Titan_template`），并自动应用以下
macOS 适配：

1. SCons 主机构建工具从 MinGW 改为 `gcc`（Windows 分支保留）。
2. 修复 `e.message` 等 Python 3 兼容问题。
3. `EXEC_PATH` 为空时不调用 `PrependENVPath`，`rtconfig.py` 不再硬编码 Windows 路径。
4. **把 SDK `libraries/` 的对象文件放进工程 `build/libraries/`**，避免写入只读 SDK。
5. 建立 SDK 符号链接并生成 VS Code 配置。

复制后，若示例源码需要适配 Unix 签名/接口，仍需按编译错误手工修复，例如
`Titan_basic_key_irq` 的 `key_callback` 签名（见开发手册第 14 节）。

### 从空工作区开始

工具链不要求预先存在任何工程。配置好 `SDK_ROOT` 和工具依赖后，可以在空工作区中：

```bash
tools/macos/tb doctor
tools/macos/tb setup
tools/macos/tb new Blink --from Titan_basic_blink_led
tools/macos/tb build -p Blink -j8 -s
tools/macos/tb clean -p Blink -- --dry-run   # 只预演，不删除 rtthread.*
```

`tb setup` 在没有工程时只建立 pack 链接并提示使用 `tb new`；自测也不依赖预置的
Blink/Buzzer 工程（工程相关测试使用临时目录或假环境）。

### 官方 SDK 布局（v0.3.0 起）

`tools/macos/` 本身就是可直接放入官方 SDK 的独立工具目录。把整个目录复制到
官方仓库的 `tools/macos/` 后，工具会自动识别 `<sdk>/project/`、`rt-thread/`、
`libraries/` 布局：

- 工程目录为 `project/`，新建工程写入 `project/<NAME>/`；
- 本地配置为 `tools/macos/config/local.env`（示例同步提供）；
- `SDK_ROOT` 默认是 SDK 仓库根；官方仓库不捆绑 DFP pack，flash/debug/`targets`
  需要先在本地配置中设置 `PYOCD_PACK`；
- 根 `.vscode/` 生成在 SDK 仓库根，任务命令自动指向 `tools/macos/tb`；
- 工具自身说明见 [tools/macos/README_zh.md](tools/macos/README_zh.md) 与
  [tools/macos/README.md](tools/macos/README.md)。

```bash
# 在官方 SDK 仓库根目录执行
cp tools/macos/config/local.env.example tools/macos/config/local.env
./tools/macos/tb doctor
./tools/macos/tb setup
./tools/macos/tb new Blink --from Titan_basic_blink_led
./tools/macos/tb build -p Blink -j8 -s
```

> **不要直接 build 官方 `project/` 中的原始示例**：它们没有为 macOS 适配
> `variant_dir`，直接编译会把 `libraries/HAL_Drivers/*.o` 等写入 SDK 参考目录。
> `tb build` 会在调用 scons 前预检并拒绝这类工程（退出码 2），请先用
> `tb new NAME --from <示例>` 创建适配后的副本。
>
> `tb clean` 的预演保护同时覆盖命令行参数和 `SCONSFLAGS` 环境变量；例如
> `SCONSFLAGS=-n tools/macos/tb clean -p Blink` 不会删除 `rtthread.*`。
> `DEBUG=1` 等 SCons 变量赋值（argv 或 `SCONSFLAGS`，位于字面 `--` 之前）不是清理
> 目标，不会阻止普通完整清理；若要清理含 `=` 的具体目标，请在字面 `--` 之后传入
> （`tb clean -p NAME -- -- DEBUG=1`）。

本仓库当前仍使用独立工作区布局（`projects/` 与根 `config/`），两种布局共用同一套
`tools/macos/` 实现与测试；官方布局的 doctor/setup/new/build/clean 预演/测试以及一次
硬件烧录已在本地 SDK 构造的同等目录中验证。

## 目录结构

```text
.
├── README.md
├── AGENTS.md                     # 其他 agent 的接力和硬规则入口
├── CHANGELOG.md
├── config/
│   ├── local.env.example         # 复制为 local.env（被忽略）
│   ├── local.env                 # 本机配置，不纳入 Git
│   └── packs/                    # setup 创建的 pack 符号链接（被忽略）
├── docs/
│   ├── macOS-development.md
│   ├── toolkit.md                # CLI / 架构 / 扩展指南
│   ├── agent-handoff.md          # 当前状态、待办、接力约定
│   ├── verification-log.md       # 按日期记录验证证据
│   └── reference-materials.md    # 参考资料清单与用途
├── projects/                     # 工作区工程（当前 3 个，可扩展）
│   └── Titan_basic_blink_led/    # 每个工程下有 .vscode/ 与 SDK 链接
├── tools/macos/                  # 可放入官方 SDK 的独立工具目录
│   ├── tb                        # 统一入口（bash 包装 → Python）
│   ├── tbtool/                   # 工具链实现（仅 Python 标准库）
│   ├── env.sh                    # 布局识别与配置解析
│   ├── config/
│   │   ├── local.env.example     # 官方布局配置示例；local.env 被忽略
│   │   └── packs/                # 官方布局下 setup 创建的 pack 链接（被忽略）
│   ├── tests/                    # 自测（unittest + shell 包装）
│   ├── README.md / README_zh.md  # 工具自身文档（可随 PR 提交）
│   ├── pyocd_noop.py             # 注入给 pyOCD 的空用户脚本（禁用本地 pyocd_user.py）
│   └── hold-titanboard-serial.py # 稳定的串口保活脚本
├── scripts/                      # 旧路径兼容包装（不属于官方 SDK 工具目录）
│   ├── tb                        # → ../tools/macos/tb
│   ├── env.sh                    # → ../tools/macos/env.sh
│   └── build.sh / clean.sh / setup.sh / flash.sh / debug.sh / serial.sh
├── toolchains/arm-gnu-toolchain/ # 本地工具链（不纳入 Git）
└── .vscode/                      # 工具链生成的总工作区配置
```

## 环境与配置

- **工具链**：Arm GNU Toolchain 15.3.1（`toolchains/arm-gnu-toolchain`，不纳入 Git）。
- **Python / SCons / pyOCD**：Python 3.12.15、SCons 4.11.1、pyOCD 0.45.1，位于 `.venv`。
- **离线**：本工作区不联网安装依赖；缺失的工具需提前准备。
- **本地配置**：`config/local.env` 至少设置 `SDK_ROOT`；可选覆盖
  `TB_REFERENCE_DIR`、`PYOCD_PACK`、`TB_DEFAULT_PROJECT`、`TB_PROJECT`、
  `ALLOWED_TARGETS`、`TB_GDB_PATH`。
  默认 pack 路径为 `<TB_REFERENCE_DIR>/PyOCD_0.2.9/packs/Renesas.RA_DFP.6.1.0.pack`，
  未显式设置参考目录时会优先从 `SDK_ROOT` 的父目录推导。
  官方 SDK 布局使用 `tools/macos/config/local.env`；在该布局中 `SDK_ROOT` 默认是
  SDK 仓库根，`project/` 为工程目录，通常只需设置 `PYOCD_PACK`。

## VS Code

在仓库根目录打开 VS Code，`.vscode/` 中已生成：

- 任务：`doctor`、`setup`、`list`、`build`、`clean`、`flash`、`serial monitor`、
  `debug server`，以及每个工程固定的 `build [NAME]` 任务。`build`/`flash`/`debug`
  通用任务会通过输入框选择工程；`flash`/`debug` 还会要求选择目标
  （仅 JF/KF 两项，无默认值）。
- 启动配置：**每个工程一个固定的 Debug 配置**（`TitanBoard: Debug [NAME]`），
  其 `preLaunchTask` 是对应的 `TitanBoard: build [NAME]`，因此构建与调试不会
  因为两次独立选择而落到不同工程。
- VS Code 任务暂未提供多探针 UID 选择器；连接多块 TitanBoard 时请在终端用
  `--probe <Unique ID>`。
- 也可以直接打开单个 `projects/<name>` 目录，使用该工程自己的 `.vscode/`。
- 生成的 launch 配置包含 `serverpath`（工作区 pyOCD）、`gdbPath` 与
  `armToolchainPath`（工作区 toolchain），以及适配 pyOCD 0.45.1 的
  `overrideGDBServerStartedRegex`。
- **GDB 15.3.1 断点崩溃**：Arm GNU Toolchain 15.3.1 的 `arm-none-eabi-gdb`
  （16.3.90）在本项目 ELF 上执行 `-break-insert` 会 SIGSEGV；`tb debug` 的
  attach/detach 不受影响。请用本地 `local.env` 的 `TB_GDB_PATH` 指向一个可用的
  `arm-none-eabi-gdb`（本机为 e2 studio 自带的 13.2.Rel1 GDB）并重新运行
  `tb vscode`；该设置会写入绝对 `gdbPath` 与同目录 `armToolchainPath`。
- 实测（cortex-debug 1.12.1 + GDB 13.2）：根配置与工程配置均完成
  `preLaunchTask` 构建 → session → `main` → `hal_entry.c:44` 断点 → 下一行 →
  结束；未在真实 UI 中覆盖目标选择器或多探针选择。
- 这些文件由 `tools/macos/tb vscode` 管理；文件带有
  `.vscode/titanboard-toolkit.json` 标记，其中记录每个生成文件的 SHA-256。
  若文件被手工修改、被删除，或遇到无文件哈希的旧标记，工具会跳过而不覆盖；
  确认要覆盖时使用 `--force`。旧版工具生成且未被修改的配置会在路径迁移后自动升级。
  新增工程后重新运行 `tools/macos/tb vscode` 可刷新根任务中的工程选择列表与
  Debug 配置；`tb new` 也会自动刷新根配置。
- SDK 示例自带的工程级 `.gitignore` 会忽略工程内的 `/.vscode`，因此单工程配置
  通常只存在于本机；根 `.vscode/` 以及生成的标记文件按需纳入 Git。缺失时
  运行 `tb vscode` 即可重建。

## 参考目录只读约定

- `TB_REFERENCE_DIR`（见 `config/local.env`）指向的参考目录只作原始资料；
  **构建产物不得写入该目录**。
- 已发现并修复的旧问题是：未适配的 `SConstruct` 会把 `libraries/HAL_Drivers/*.o`
  写在 SDK 源目录，Python 导入 `rt-thread/tools` 还会留下 `__pycache__`。
  工具链现在通过 `variant_dir='build/libraries/HAL_Drivers'` 与
  `PYTHONDONTWRITEBYTECODE=1` 避免，并由 `tb doctor` 的 `reference hygiene` 项检查。
  v0.3.1 起 `tb build` 还会在调用 scons 前预检未适配工程并拒绝（退出码 2）。
- 若检查失败，先确认那些生成文件确为本次构建产物，再手动清理；不要把 SDK 源码本身删掉。
  详情见 [docs/toolkit.md](docs/toolkit.md) 与 [docs/agent-handoff.md](docs/agent-handoff.md)。

## 文档索引

- [macOS 开发手册](docs/macOS-development.md)：环境、探针掉线记录、串口、排查清单、其他示例实测。
- [工具链参考](docs/toolkit.md)：命令细节、项目解析、VS Code、串口/保活、架构、扩展方式、测试。
- [官方布局工具说明（中文）](tools/macos/README_zh.md) / [English](tools/macos/README.md)：
  可随 SDK PR 提交的独立工具目录说明。
- [接力指南](docs/agent-handoff.md)：当前验证状态、待办、硬规则、文件地图。
- [验证日志](docs/verification-log.md)：按日期记录命令与结果。
- [SDK 示例构建覆盖](docs/sdk-example-build-matrix.md)：本地 SDK 1.0.0 的 `tb new`/构建结果与已知源码级阻塞。
- [剩余硬件验证操作单](docs/hardware-validation-runbook.md)：当前仅剩真实双板验证的操作步骤。
- [参考资料清单](docs/reference-materials.md)：参考资料的用途与 macOS 可用性。
- [AGENTS.md](AGENTS.md)：给其他 agent 的最短入口。

## Windows 说明

`SConstruct` 保留 Windows 的 MinGW 分支。`tools/macos/tb` 及其串口保活逻辑按 macOS 编写；
Windows 请继续使用 RT-Thread Studio 流程。macOS 上不使用 MinGW。
