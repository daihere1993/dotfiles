# 架构与扩展

## 数据流

```text
shared/packages.json ── 管理普通 Nix 包、Windows 来源与版本条件
home/config/         ── 应用原生配置、Git include、Starship 和别名
ai-agent/            ── AGENTS.md、skills/93g-<name>/SKILL.md
.agents/skills/      ── 93p-<name>/SKILL.md（仅本项目）
  ├─ home.nix + zsh.nix + codex.nix → Home Manager / Zsh
  └─ platforms/windows/main.ps1 → files.ps1 / packages.ps1 / clash.ps1
scripts/             ── macOS 生命周期、Agent 更新与历史迁移
tests/               ── Shell、PowerShell、Python 隔离夹具
```

macOS 以 Flake 锁定输入，configuration.nix 保持 nix-homebrew、WezTerm 和 Herdr。home.nix 读取清单中 nix 为真的 pkgs 属性。需要定制构建、Python 模块、字体以外的 Home Manager 程序或 Homebrew 包沿用专属模块。Starship 原生 TOML 经 fromTOML 导入，Zsh 加载同一份 aliases.sh。Mac 全量重建仍会尝试更新 Codex 定义和用户 Agent，可显式跳过。

Windows bootstrap 和 rebuild 共用检查与应用逻辑。新机器先建立包管理能力，已有环境只补缺。WinGet 使用精确包 ID 和 --no-upgrade，下载的 ZIP 与字体需通过 SHA256。Node、Python、Neovim 检查最低版本，版本过旧会报告冲突。Windows 默认不升级已有工具，显式设置 DOTFILES_UPDATE_AGENTS=1 才会尝试升级 WinGet 受管的 Agent，--skip-agent-updates 优先。Cursor 安装器单独管理。

Windows 每个模块独立报告错误。应用操作有登录会话互斥锁。检查、预览不会安装或落盘。检查返回 2 代表配置有差异，必需工具缺失或模块异常返回 1。可选工具逐项报告。Mac --check 和 --dry-run 仅检查入口、机器文件和 darwin-rebuild，不执行 Nix 求值。

## 所有权

| 内容 | Windows 行为 | 修改方式 |
|---|---|---|
| WezTerm、Neovim | Lua 入口加载仓库，nvim/lua 使用 Junction | 修改源文件后重载应用 |
| Git、Bash | 在已有配置中补充 include/source | 私人覆盖放 local.inc、local.sh |
| Agent Rules、GLM 模型目录 | 比较内容并托管复制 | 修改仓库后 rebuild --only agents |
| Skills | 单个目录联接，本机登记名称与目标 | 外部技能保留，退役只移除目标仍匹配的已登记联接 |
| GLM Profile、Neovim 锁、LazyGit | 仅首次写入 | 本机自行调整，后续保留 |
| 本机路径、代理映射、凭据 | 用户目录，独立于仓库 | 不写入 Git、日志或 CI |
| 历史、缓存、插件和会话 | 由应用维护 | 不同步 |

Windows 在 ~/.config/dotfiles/local.json 中可设置 WorkDir、ProxyPort 和 [Clash](clash.md)。工作目录默认选仓库上级目录，失效时回到 Home。DOTFILES_WORKDIR 和 DOTFILES_GIT_BASH 可覆盖启动目录与 Git Bash 路径。PowerShell 按当前用户目录注册入口。移动仓库后从新位置重新初始化。Mac 机器身份来自本地 .machine.nix。

Git Bash 使用交互式加载保护。代理端口默认从 Clash config.yaml 探测，设置 ProxyPort 为 0 表示停用。代理启停后运行 `dotfiles-proxy` 或打开新终端。已有手动代理优先，TUN 设置不做切换。Mac 的 Zsh 仍探测 7897，本地覆盖见 Mac 文档。

## Agent 与凭据

Windows 的 GLM Key 放在 ~/.config/dotfiles/glm-api-key，限制文件访问权限。Mac 使用 .local/secrets/glm-api-key。不要在命令行传入密钥。glm.config.toml 使用独立身份验证命令，支持 glm-5.3-flash、glm-5.4 和用户保存的推理强度。仅手动调用 cc、co、cow、cog、cogw 才会使用原有跳过批准或沙箱限制的参数。日常运行与验证使用普通命令。

## 扩展

1. 新工具先在 shared/packages.json 增加唯一 name、mac、Windows 提供方式和必要性。普通 Nix 依赖标记 nix，mac 使用相对 pkgs 的点分属性路径，例如 `nerd-fonts.hack`。每个路径必须解析到可构建的包。仅平台支持的工具留在对应模块并记录差异。更新清单测试。
2. 配置优先沿用应用原生文件，分别选择 Home Manager 和 Windows 部署方式。明确静态、生成、首次写入或运行时所有权。共享别名必须同时兼容 Bash 与 Zsh。
3. 全局 Skill（93G）放在 `ai-agent/skills/93g-<name>/`，新增或改名后 rebuild。项目 Skill（93P）放在 `.agents/skills/93p-<name>/`，无需 rebuild。目录名和 name 一致，使用小写字母、数字和连字符，描述不超过 1024 字符。运行 `bash tests/shell/test-skill-metadata.sh`。
4. 新模块在 main.ps1 注册名称与调度，通过 Sync-File、Sync-Directory 写入，检查模式不得产生副作用。Mac 添加对应 Nix 模块或生命周期分支。新平台单独实现入口和文件映射。
5. 新测试使用临时目录，覆盖首次运行、重复运行、路径空格、权限或网络失败和恢复。将验证命令加入 .github/workflows/check.yml 并更新能力矩阵。
