# 剩余硬件验证操作单（PR 提交前）

> 记录日期：2026-12-16；2026-12-17 00:20 更新（Asia/Shanghai）
> 当前状态：真实串口、官方 `main` 固件烧录、`--keepalive` 从零启动（探针已枚举）、
> 等待重新插入探针、未知占用者拒绝、运行中保活接管、GDB attach/detach 均已完成；
> VS Code `cortex-debug` 也已用 GDB 13.2（`TB_GDB_PATH`）完成。**只剩真实双板待验证**。
> 完成后把命令、退出码与结论写入 [verification-log.md](verification-log.md)，再决定
> 是否推送 PR（本地 PR 分支见 [agent-handoff.md](agent-handoff.md)）。第 2、3 节已实施，
> 保留作为记录；剩余为第 1 节。

## 0. 开始前

```bash
# 在仓库根目录（或官方 main 克隆根目录）执行
tools/macos/tb doctor
ps aux | grep '[h]old-titanboard-serial' || true
```

- 确认至少有一个探针在线；当前若已有 `tb hold --probe`/`tb serial` 持有串口，
  不要在未准备替代保活时结束它。
- 操作只读 SDK 参考目录；不要把烧录/构建产物写进 `libraries/` 或 `rt-thread/`。
- 硬件串口、探针 UID、PID 等本机值不要写入公开文档；用 `<UID>`、`<serial-port>`、
  `<keepalive-pid>` 占位符。
- 若硬件再次离线，`tb doctor` 会显示 serial/probe 警告；先重新连接 USB-DBG。

## 1. 真实双板 `--probe` 与串口映射

需要两块 TitanBoard（当前环境只有一块）。

1. 连接两块板，确认两块都保持在线（各自需要虚拟串口被打开，或尽快操作）。
2. 运行 `tools/macos/tb doctor`，应看到：
   - `probe` 警告“检测到多个 TitanBoard ... 探针，烧录/调试需 --probe 指定”；
   - `serial` 项列出 **两个端口及各自 UID**。
3. 记录映射：`<serial-port-A> [<UID-A>]`，`<serial-port-B> [<UID-B>]`。
4. 只给板 A 建持久保活：
   ```bash
   tools/macos/tb hold --probe <UID-A>
   ```
   然后用 `tb doctor` 确认 PID 只出现在 A 的端口；B 端口不应被这个 holder 占用。
5. 烧录/调试选择：
   ```bash
   tools/macos/tb flash -p Blink --target r7ka8p1kf --probe <UID-A> --keepalive
   ```
   - 应只复用/启动 A 的串口保活，pyOCD `-u` 必须是 `<UID-A>`；
   - 若给 `--probe <UID-B>`，应只绑定 B；A 的保活不应被误认为 B 的保活。
6. 负向验证：
   - 不传 `--probe` 时，`tb flash -p Blink --target r7ka8p1kf` 应报多探针必须指定
     `--probe`，且不能烧录；
   - 不传 `--probe` 且两块串口都在线时，`tb hold` / `tb serial` 应报 ambiguous，
     不猜选端口。
7. 把结果（多板端口/UID 映射、A/B 选择结果、拒绝行为）写入 verification-log。

## 2. `--keepalive` 等待重新插入探针

这条验证看的是“探针尚未枚举，先启动命令，再插入 USB-DBG”的等待分支。

1. 确认没有 holder：
   ```bash
   ps aux | grep '[h]old-titanboard-serial' || true
   ```
   必要时先按 [agent-handoff.md](agent-handoff.md) 的保活注意事项准备替代进程。
2. 物理拔掉 USB-DBG，等待 `tb doctor` 的 serial/probe 变为警告（或至少等 12 秒）。
3. 在终端运行（可先构建好 `project/Blink`；不要先插回板卡）：
   ```bash
   tools/macos/tb flash -p Blink --target r7ka8p1kf --probe <UID> --keepalive
   ```
4. 看到 `[keepalive] 等待 TitanBoard 虚拟串口...` 后重新插入 USB-DBG。
5. 预期：托管保活打开 `<serial-port>`、复用 `<UID>`、烧录成功（pyOCD 退出码 0），
   命令结束后托管进程关闭；随后尽快启动持久 `tb hold --probe <UID>` 或
   `tb serial --probe <UID>`，避免探针在约 11 秒后掉线。
6. 记录等待到打开的时间、是否成功；如果失败，记录完整 stderr 与本机状态。

## 3. VS Code `cortex-debug` 完整流程（已完成 2026-12-17，保留记录）

> 实测：cortex-debug 1.12.1 + e2 studio GDB 13.2（`TB_GDB_PATH`），根配置与工程配置均完成
> build → session → main → `hal_entry.c:44` 断点 → next → 结束。默认 GDB 15.3.1 的
> `-break-insert` 会 SIGSEGV；详见 [verification-log.md](verification-log.md) 顶部与
> [macOS-development.md](macOS-development.md) 第 7.3/20 节。

当前本机未安装 `marus25.cortex-debug` 扩展；按“不联网安装依赖”规则未安装。
获得用户授权后，在 VS Code 中安装 `marus25.cortex-debug`（可能还需要 Microsoft C/C++
扩展）。

1. 在仓库根或官方 SDK 根打开 VS Code；确认 `.vscode/tasks.json` 与 `launch.json`
   指向 `tools/macos/tb` 和正确的工程/pack 路径（必要时先 `tb vscode`）。
2. 选择一个工程（如 `Blink`），执行 `TitanBoard: Debug [Blink]`：
   - 先执行固定工程的 `TitanBoard: build [Blink]`；
   - 由 cortex-debug 启动 pyOCD GDB server（root launch 配置）；
   - 确认能停到 `hal_entry.c` 的断点、继续运行、再 detach。
3. 单工程方式：打开 `project/<NAME>`（或独立工作区 `projects/<NAME>`）重复一次。
4. 记录扩展版本、launch 配置、断点位置、attach/detach 结果与截图/日志；
   失败时记录 VS Code 输出面板和 pyOCD 日志。
5. 注意：当前 `launch.json` 还没有多探针 UID 选择器；需要多板时临时在终端用
   `--probe`，或后续增强 VS Code 配置。

## 4. 完成后

- 更新 `docs/verification-log.md` 与 `docs/macOS-development.md` 的验证状态表；
- 更新 `docs/agent-handoff.md` 的待办与当前状态；
- 如要提交 PR，按 `docs/agent-handoff.md` 的 PR 步骤同步官方克隆、清理验证用的
  `.venv`/`toolchains`/`project/Blink` 等本机产物，确认 `git status` 只含 PR 内容后再推送。
