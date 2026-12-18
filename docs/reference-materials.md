# 参考资料清单与用途

位置：`$TB_REFERENCE_DIR`（见 `config/local.env`，**只读**）。
工具链只读取其中两样：SDK 目录与 pyOCD 的 DFP pack；其余为可选参考资料。

## 1. 资料与工具链的关系

| 资料 | 内容 | macOS 工具链中的用途 / 状态 |
| --- | --- | --- |
| `sdk-bsp-ra8p1-titan-board-1.0.0/`（及同名 zip） | RT-Thread 源码、`libraries/HAL_Drivers`、30 个 `project/` 示例、板卡 PDF、README | **使用**：`SDK_ROOT` 指向解压目录；`tb setup` 把 `rt-thread/`、`libraries/` 符号链接到工程；`tb new` 从 `project/` 复制示例 |
| `PyOCD_0.2.9/packs/Renesas.RA_DFP.6.1.0.pack`（及 `PyOCD_0.2.9/` 目录） | CMSIS-Pack 集合 | **使用**：`PYOCD_PACK` 指向该 pack；`tb flash/debug` 每次显式 `--pack`；`tb targets` 从此 pack 读取目标 |
| `GNU_Tools_for_ARM_Embedded_Processors_13.3/`（及 zip） | Arm 官方 13.3 `arm-none-eabi` 工具链；manifest 显示为 `i686-w64-mingw32`（Windows 宿主） | **不使用**：工作区已有 Apple Silicon 的 Arm GNU Toolchain 15.3.1，位于 `toolchains/`。不要把 Windows 版工具链误当成本机编译器 |
| `TitanBoard开发板资料/RT-Thread Studio(开发工具).zip` | RT-Thread Studio IDE | 可选。当前 CLI 流程不依赖；本次未在 macOS 上验证 |
| `TitanBoard开发板资料/Renesas-FSP_rasc_v6.0.0.zip` | FSP / RASC 配置工具 | 可选。工程的 `ra/`、`ra_gen/` 已随 SDK 提供，当前构建不需要重新生成；未在本机验证 |
| `TitanBoard开发板资料/Renesas_Flash_Programmer_Package_V32000-doc.zip` | Renesas Flash Programmer 文档/工具 | 可选。当前烧录使用 pyOCD；RFP 流程未使用 |
| `TitanBoard开发板资料/先看我.txt` | 上述压缩包的用途说明 | 已阅读并归纳到本文件 |

## 2. 目录结构速览

```text
TitanBoard开发板资料/
├── GNU_Tools_for_ARM_Embedded_Processors_13.3/   # Windows 工具链（未使用）
├── GNU_Tools_for_ARM_Embedded_Processors_13.3.zip
├── PyOCD_0.2.9/                                  # CMSIS-Pack 集合
├── PyOCD_0.2.9.zip
├── sdk-bsp-ra8p1-titan-board-1.0.0/              # SDK（使用）
├── sdk-bsp-ra8p1-titan-board-1.0.0.zip
└── TitanBoard开发板资料/
    ├── 先看我.txt
    ├── RT-Thread Studio(开发工具).zip
    ├── Renesas-FSP_rasc_v6.0.0.zip
    ├── Renesas_Flash_Programmer_Package_V32000-doc.zip
    ├── sdk-bsp-ra8p1-titan-board.zip
    └── TitanBoard开发板资料.zip
```

## 3. SDK 中值得查阅的资料

- `docs/ra8p1-datasheet.pdf`、`docs/ra8p1-user-manual.pdf`。
- `docs/Titan_Board_schematic.pdf`（硬件对照时使用；前序排查参考过第 2、6、10 页）。
- `project/` 下 30 个示例；`tb list --sdk` 会列出可用的顶层与嵌套示例名。
- `README.md` / `README_zh.md` 说明 RT-Thread Studio 流程与板卡信息。

## 4. 只读与取证约定

- 不要修改、解压覆盖、移动上述目录/压缩包。SDK 目录会被工程以符号链接引用。
- 构建工具链**不得**在 `SDK_ROOT/libraries` 或 `SDK_ROOT/rt-thread` 下产生
  `.o/.d/.a/.pyc` 或 `__pycache__`；`tb doctor` 会检查。原始 SDK zip 中
  没有这些文件，可作为"是否误生成"的对照。
- 如果需要核对某个文件是否属于原始 SDK，可在只读 zip 上查找，例如：

  ```bash
  unzip -l "$TB_REFERENCE_DIR"/sdk-bsp-ra8p1-titan-board-1.0.0.zip \
    | grep 'libraries/HAL_Drivers/.*\.o$'
  ```

  空结果表示 zip 内没有该构建产物。用于清理前取证时，记录命令与结果。
- 如果未来需要把参考资料搬到别的路径，`config/local.env` 的 `TB_REFERENCE_DIR`
  与 `SDK_ROOT` 均可改；`README.md` / `docs/toolkit.md` 中的默认路径也应同步更新。

## 5. 版本与已知注意点

- `PyOCD_0.2.9` 是**参考资料目录名**（其 pack 集合版本），**不是**当前运行的
  pyOCD 版本；当前工作区使用 `.venv` 中的 pyOCD 0.45.1。
- 该 pack 中 `R7KA8P1` 系列有多个设备定义；工具链只允许 `r7ka8p1jf` 与
  `r7ka8p1kf`，不要因为 pack 中存在其他 RA8P1 设备就放宽白名单。
- 更详细的硬件现象见 [macOS-development.md](macOS-development.md)。
