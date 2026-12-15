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

Windows 上 Herdr 的新面板使用 Git Bash 登录 Shell。移动 Git 后执行 `rebuild --only herdr`，再用 `herdr server reload-config` 刷新运行中的服务。已有面板保留原进程。如果在打包应用内运行初始化，AppData 可能被重定向，请在日常 WezTerm 会话中执行 `doctor` 核对。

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
