# Dotfiles · macOS 与 Windows

一份仓库维护 Apple Silicon Mac 和原生 Windows 开发环境。Mac 使用 Nix、nix-darwin、Home Manager 与 Zsh，Windows 使用 PowerShell、WinGet 与 Git Bash。两端共享终端、编辑器、Git、Agent 和常用命令。

## 第一次安装

将仓库克隆到长期保留的位置。先检查工作树和本机配置，已有环境先看[迁移与回滚](docs/migration.md)。只从可信仓库执行安装命令。

**Windows x64** 需要 Git for Windows、Windows PowerShell 5.1、WinGet 和联网能力。在仓库根目录执行以下命令。RemoteSigned 仅作用于当前进程，仍遵守组织策略。

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\bootstrap.ps1 --dry-run
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\bootstrap.ps1
```

如提示 Cursor Agent 缺失，使用 [Cursor 官方安装说明](https://cursor.com/docs/cli/installation) 安装。打开新的 WezTerm 窗口，默认进入 Git Bash。已打开的终端可能仍使用旧 PATH。

**macOS** 使用普通登录账号，在仓库根目录运行以下命令。参见 [Mac 安装与迁移](docs/macos.md)。

```sh
./scripts/bootstrap.sh
exec zsh
```

## 日常维护

Windows WezTerm 使用 Ctrl+Shift+N 新建窗口、Ctrl+Shift+T 新建标签页、Ctrl+Shift+R 重载配置。macOS 对应 Cmd+N、Cmd+T 和 Cmd+R。两端使用 rose-pine-moon。Windows 默认字号 12.5、不透明度 95%，macOS 保持 15 和 80%。

### WezTerm 与 Herdr Space

Windows 上直接启动 WezTerm 时，首个窗口的 Git Bash 会自动运行 `herdr`。退出 Herdr、未安装或启动失败时会回到 Git Bash。新建标签页和分屏仍使用普通 Git Bash，可手动运行 `herdr`。显式指定启动命令、隔离预览和 Herdr 内部面板会跳过自动启动。

无参数启动会补齐下面三个 Space，保留已有 Space 和焦点。直接执行 herdr.exe 或指定参数会跳过补齐。按 Ctrl+B 后按 W 打开选择器，Shift+数字切换 Space，数字切换 Tab。

| Windows Space | 环境 | 项目根目录 |
| --- | --- | --- |
| Git Bash | Git Bash | WorkDir，默认仓库父目录 |
| WSL | Ubuntu-24.04 Zsh | `~/dev_space/projects` |
| PowerShell | Windows PowerShell | WorkDir，默认仓库父目录 |

Windows 上 Tab 名称仅供显示，自行 cd 进入目录。旧 linux/ 和 ps/ 前缀仍可选环境，其他自定义 Space 使用 Git Bash。不要改动固定 Space 的名字，否则下次启动会补齐原名。macOS 沿用原有 Zsh 配置。

Herdr 保存布局，dotfiles 在对应系统的 `~/.local/state/dotfiles/herdr` 下按会话、面板编号保存路径。新分屏使用该 Tab 最近记录的目录。恢复时优先用面板自己的目录，目录失效则退回项目根目录。路径保存在本机，不同步。手动删除并同名重建会话可能复用旧编号和路径。已退出的普通进程不会恢复。

部署时运行 `rebuild --only shell` 和 `rebuild --only herdr`，再执行 `herdr server reload-config`。移动 Git 后重新部署 herdr。使用 `doctor --only herdr` 核对路径，打包应用可能重定向 AppData，请在 WezTerm 内检查。禁用分流可在 ~/.bashrc 加载 dotfiles 前设置 `export DOTFILES_SPACE_ROUTING=0`。已运行的面板不受影响。

Windows 启用 WSL 与虚拟机平台后先重启。在 Git Bash 运行 `rebuild --only wsl`，按 Ubuntu 提示创建普通用户。首次启动未完成时从开始菜单打开 Ubuntu 24.04 完成初始化后重跑。用 `wsl.exe -l -v` 确认版本为 2，用 `doctor --only wsl` 检查 Zsh 和 Starship。Linux 不可用时面板会提示并退回 Git Bash。

WSL 的独立 Linux flake 复用仓库的 Zsh、别名和主题。配置快照与首次生成的锁文件保存在 Linux 的 `~/.config/dotfiles/wsl`，再次运行同一重建命令可更新快照。Linux 凭据、代理和项目工具链独立配置，不跨平台共享 node_modules。

重建会将原有的普通 Zsh 启动文件备份到 Linux 的 `~/.local/state/dotfiles/wsl/backups`，并迁出旧快照中的 `.original` 备份。若两处都有同名备份，请先比对并将快照内的备份移到快照外，再重试。迁移不会清除历史 Nix Store 副本。若旧备份包含密钥，建议轮换。

部署全部三个模块后，在仓库根目录运行 `powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File tests/spaces.ps1`。测试仅重启独立测试会话，检查三个环境、Tab 改名、分屏和目录恢复。

```sh
rebuild --dry-run
rebuild --check
rebuild --skip-agent-updates
rebuild
```

- 在任意目录运行，默认使用登记的长期仓库。自行处理 Git 同步，重建不会自动拉取、提交或推送。
- Windows 还提供 `doctor`，用 `rebuild --only shell` 单独部署。可选模块为 packages、shell、git、wezterm、nvim、herdr、agents、clash。Mac 的单模块范围见 Mac 指南。
- Windows 用 `rebuild --repo "D:\work trees\trial" --launch` 试用可信分支。省略 --launch 只生成隔离目录。Mac 用 `rebuild --repo "/path/to/checkout"`。
- 共享配置放在 `home/config`，Agent 规则和技能放在 `ai-agent`。Windows 机器覆盖文件为 `~/.config/dotfiles/local.json`，Git 身份覆盖放在 `~/.config/git/local.inc`。不要把私人配置放入版本库。

## 维护手册

- [架构、配置所有权和扩展指南](docs/architecture.md)
- [双平台能力与实测记录](docs/verification.md)
- [Windows Clash Verge 映射](docs/clash.md)
- [迁移、备份、故障排查](docs/migration.md)
- [原有 Mac 工作流与特殊配置](docs/legacy.md)
