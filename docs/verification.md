# 平台能力矩阵与验收记录

记录本次 Windows x64 实测。Mac 列描述仓库实现，缺少获授权 Mac，所有 Mac 实机行为仍待验证。工具清单见 [packages.json](../shared/packages.json)，Mac 详细安装与回滚见 [macos.md](macos.md)。

| 能力 | macOS | Windows 实现、来源和验证 |
|---|---|---|
| 初始化与重建 | Nix Flakes、nix-darwin、Home Manager、nix-homebrew、.machine.nix、~/.dotfiles | PowerShell 与用户 bin，连续两次完整重建及 doctor 均返回 0，配置无漂移 |
| 终端 | Homebrew WezTerm、背景模糊、Cmd 键 | 已有 WezTerm，~/.wezterm.lua 加载共享 Lua，实测 Bash、120×36、工作目录、二标签与恢复，未目视验收 |
| 字体 | Nix Hack Nerd Font、Sarasa Gothic | 上游校验归档，用户 Fonts 目录。ls-fonts 命中两种字体 |
| Shell、Prompt | Zsh 补全、历史、建议、高亮、Starship | Git Bash 登录及交互加载、WinGet Starship、共享 aliases.sh 和 starship.toml。未移植 Zsh 专有插件 |
| Git 与 SSH | Home Manager、local.inc、SSH 复用 | Git for Windows、~/.gitconfig、~/.ssh/config，Git Bash 与系统 SSH 均解析 GitHub 443。未做远程认证 |
| Node.js、pnpm | Nix | WinGet，实测 v26.15.0 和 12.29.0。项目自行锁定 Angular、Electron、TypeScript，未验证具体项目或 MSVC 构建 |
| Python、PyYAML | python3.withPackages | Python 3.13.17 与 pip PyYAML，临时 YAML 夹具通过 |
| curl、jq、rg、fd、tree-sitter、make、unzip | Nix | 系统工具或 WinGet，命令检测通过。未验证全部原生插件构建 |
| bm、Herdr | Nix beautiful-mermaid-cli、Homebrew Herdr | npm bm 0.2.4、上游 Herdr 0.9.5，版本实测，%APPDATA%/herdr/config.toml 已部署 |
| Neovim | Nix 0.12+，~/.config/nvim | 官方 0.13.0 归档，%LOCALAPPDATA%/nvim。vim.pack 识别 26 个插件，Mason 安装 LuaLS 与 StyLua。Windows 关闭可选原生 FZF，补全使用 Lua 实现 |
| 编辑器依赖 | Nix 与系统编译工具 | WinGet WinLibs GCC 16.2.0，pip pynvim 0.6.0，npm neovim 5.5.0。12 种 Tree-sitter 语法、LuaLS 初始化与 StyLua 格式化实测通过 |
| LazyGit | Home Manager | WinGet 0.67.0，%LOCALAPPDATA%/lazygit/config.yml。在临时 Git 仓库启动并读取到工作区面板，测试超时后退出，未执行写操作 |
| Codex、GLM | Nix 固定版本、用户可写 Profile、密钥文件 | WinGet Codex CLI 0.174.0。~/.codex 下可写 Profile 和双模型目录，debug prompt-input 可离线加载。未调用真实模型 |
| Claude、Cursor | 用户安装及更新、Cursor Keychain | WinGet Claude、Cursor 官方安装器，版本检查通过。未测试账户登录或付费操作 |
| Rules、Skills | Home Manager 外部链接 | Rules 复制到 .codex、.claude、.pi/agent、.zcode。6 个 Skill 分别联接到 .agents、.claude、.cursor、.zcode 的 skills 下。Codex 实际发现已验证，其他客户端未逐个验证 |
| 并发协作 | fcntl、Worktree | msvcrt 锁，临时仓库跨 Worktree 竞争、释放和退出码通过。未执行真实业务任务 |
| 代理 | Zsh、Ruby、Clash 增强文件 | Git Bash 探测本机端口，手动代理保护通过。UID 映射只运行隔离测试，未改真实订阅、未切换 TUN |
| 更新与旧版清理 | 可跳过 Agent 更新，Codex 变更留待审核，旧状态归档 | 不自动清空未知文件，用户可写设置保留，未测试实际升级或卸载 |
| 诊断与 CI | Shell 测试、Flake checks | Windows 模块测试和双平台 GitHub Actions 已编写，远端 CI 未执行 |

## 重现测试

在已部署 Windows 的普通 PowerShell 环境运行以下命令。首次两次重建会按需修改机器。最后一项可选检测仅在本机已部署共享 Agent 配置时启用。

```powershell
rebuild
rebuild
doctor
rebuild --dry-run
powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests/windows.ps1
powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests/apps-clash.ps1
powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests/packages.ps1
nvim --headless "+luafile tests/nvim-smoke.lua"
$env:DOTFILES_TEST_CODEX = '1'
python tests/apps_test.py -v
```

本机已执行 PowerShell 夹具、Python 应用测试、ShellCheck、PSScriptAnalyzer、Bash 与 Ruby 语法检查，以及 Lua、Nix、JSON、YAML、TOML 和 Python 解析。Nix 只用语法树检测，尚未实际求值。Git Bash 运行 Skill 元数据测试。Codex 提交与 Mac Clash 夹具仅在适配 Windows 工具路径等差异后模拟运行。

WezTerm 通过独立窗口与 CLI 验证。窗口中读取到中文、图标、提示符与命令输出。单标签 120×36，双标签 120×34，关闭测试标签后恢复。F11 映射通过 show-keys 检查。实际透明度、主题观感、字形、全屏切换、多屏居中和缩放仍需目视检查。未将终端文本当作屏幕截图。

Windows 实机复测 26 项依赖全部通过。首次启动 Neovim 需联网等待插件、Mason 工具和语法解析器安装完毕，再运行上述冒烟测试。测试覆盖 PowerShell 和 Git Bash 启动路径、Python 与 Node 提供程序、npm、LazyGit、Tree-sitter、Telescope、补全模块、LuaLS 和格式化。

WezTerm 中执行完整 `:checkhealth` 仍报告终端图像协议不支持。内联 PNG 显示未通过，普通文本编辑与语法高亮测试通过。另有可选语言工具链、LuaSnip 变量转换、插件弃用与快捷键重叠警告。未实际验证剪贴板、全部快捷键或业务项目的构建。
