# Apple Silicon Mac 安装与迁移

使用普通登录账号，先运行 `xcode-select -p` 验证开发者工具。缺失时通过 `xcode-select --install` 安装。在长期保留的仓库根目录执行以下操作。不要在临时 Worktree 中初始化机器。

## 迁移前

1. 检查 `git status --short` 和 `ls -ld ~/.dotfiles`。保留未提交修改。新仓库中的共享文件需要被 Git 跟踪才能进入 Flake。
2. 先备份现有 Zsh 启动文件、Agent 规则、同名 Skills、编辑器配置及本地凭据。Home Manager 会强制接管部分文件，旧的手写内容无法通过系统代际回滚恢复。备份放在仓库外的私有位置。将冲突的非托管目录移到备份位置，保留无关文件。
3. 仓库可放在任意合理路径。`~/.dotfiles` 是登记软链接。已有链接准确指向当前仓库时可继续使用。仓库搬家后若链接已失效，核对 `readlink ~/.dotfiles`，将旧链接本身重命名留存，再从长期仓库运行初始化。不要删除链接目标，也不要覆盖同名真实目录。

## 首次安装或迁移

```sh
./scripts/bootstrap.sh
exec zsh
```

脚本检查架构与登录账号，按需安装 Nix，写入未跟踪的 `.machine.nix`，初始化本地密钥占位文件并激活系统配置。系统授权在本机终端完成。已有同一仓库注册且身份有效的机器可以直接运行 `./scripts/rebuild.sh --skip-agent-updates` 安装新版入口。

Git 身份可在 `~/.config/git/local.inc` 覆盖。Shell 本机配置使用 `~/.config/zsh/local.inc`。每台机器独立维护身份和凭据。更多本机文件、更新行为与快捷命令权限见 [macOS 配置参考](legacy.md)。

## 日常操作

| 命令 | 行为 |
| --- | --- |
| `rebuild --check`、`rebuild --dry-run` | 只读检查注册路径、身份文件存在性和切换工具，输出计划概要。不会进行 Nix 求值或计算包差异。 |
| `rebuild` | 切换系统配置、检查 Agent 更新、同步 Clash 并归档旧状态。Codex 版本变化会修改工作树，留给用户审核提交。 |
| `rebuild --skip-agent-updates` | 跳过 Agent 更新，适合重复检查配置。 |
| `rebuild --only agents` | 仅更新用户级 Agent。Nix 管理的 Codex 需完整重建。 |
| `rebuild --only clash` | 同步 Clash Verge 的配置与本机映射。 |
| `rebuild --only wezterm` | 验证直接链接。编辑共享 Lua 后重新加载即可，损坏的链接需要完整重建。 |
| `rebuild --repo "/path/to/test checkout"` | 仅预览可信仓库的 WezTerm 和 Starship，使用临时 HOME 与独立进程。不会切换系统。配置可以执行代码，隔离目录不能防御恶意脚本。 |

## 验证与回滚

在仓库根目录运行以下检查。完整 Flake 检查可能需要下载和构建依赖。

```sh
bash tests/shell/run.sh
python3 tests/apps_test.py -v
nix flake check --no-write-lock-file
rebuild --check
```

在新终端切换到仓库外，连续执行两次 `rebuild --skip-agent-updates`，核对生成文件和链接没有重复。检查 `type -a bootstrap rebuild`、`alias gs`、`git config --show-origin --get user.name` 和 `nvim --headless +qa`，并在 WezTerm 实测中文、快捷键与窗口布局。

中断后先确认没有其他重建进程，再用 `rmdir ~/.dotfiles-rebuild.lock` 清除遗留空锁目录。切换失败时检查 `darwin-rebuild --help` 中的代际回滚选项，使用 `sudo darwin-rebuild --rollback` 恢复上一代系统。直接链接的配置仍读取工作树，需单独恢复对应文件。旧部署状态保存在输出中的 `~/.dotfiles-legacy.XXXXXX`，逐项检查并按原相对路径恢复，避免覆盖更新后的数据。
