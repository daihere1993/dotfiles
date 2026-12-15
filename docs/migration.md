# Windows 迁移与故障恢复

## 接入已有环境

1. 先确认长期工作树和分支。执行 README 中的 --dry-run，检查路径和工具来源。查看 `git config --show-origin --get user.name`，不要在日志中输出完整 Git、Agent 或 Clash 配置。
2. 执行 bootstrap。明确接管的冲突文件使用同目录 .dotfiles-<随机标识> 备份。普通文件使用 Windows Replace 原子替换，目录和链接先重命名再部署。同名 Skill 备份移到各 Agent 根下的 skills-backup-<标识>，防止重复发现。上级目录已是联接时会拒绝写入，先检查旧目录归属。
3. 用户 PATH 补入 ~/.local/bin 和工具目录。启动文件只添加加载语句，SSH 现有 GitHub 主机块优先保留。重开终端，检查 `type -a git ssh rebuild`、`ssh -G github.com`、`doctor`。运行两次 rebuild，比较 changes、failures 和 optionalIssues。
4. 如需覆盖，在 ~/.config/dotfiles/local.json 填写下列字段。路径示例需替换，文件不存在时自动初始化为空对象。另见 [Clash](clash.md)。

```json
{
  "WorkDir": "E:/my projects",
  "ProxyPort": 7897
}
```

## 回滚

- 先停止新的重建，记录影响路径。把当前目标改名留存，再将日志中的同路径备份改回原名。替换前确认备份是普通文件、链接还是目录。不要对联接执行递归删除。
- 例如用 PowerShell 运行 `Get-ChildItem -Force "$HOME/.wezterm.lua*"`，检查备份后，执行 `Rename-Item -LiteralPath "$HOME/.wezterm.lua" -NewName ".wezterm.lua.saved"`，再将选定备份重命名为 .wezterm.lua。没有旧文件时保留改名后的文件即可。
- 若为新装机器，移除接管的入口前逐项核对。仅撤销此次增加的 Bash source、Git include、SSH 段和 ~/.local/bin 下的三个命令。用户 PATH 在系统环境变量界面只移除不再使用的条目。工具卸载独立于配置回滚。不要清空任何 Agent 根目录、SSH 目录或其联接目标。
- Git 切换分支会立即影响直接加载的配置。恢复仓库内容后再运行相应模块。仓库迁移后从新路径执行 bootstrap，核对 ~/.config/dotfiles/root 与生成的启动器。
- 隔离预览输出临时目录。独立 WezTerm 进程将 HOME、USERPROFILE、AppData 和 XDG 路径指向该目录，默认新标签页也加载预览 Bash。关闭窗口后先核对路径、保留需要的本地文件，再移走测试联接本身。预览仅用于可信配置，应用仍可访问系统和真实用户文件。

## 排障

| 表现 | 检查与处理 |
|---|---|
| 短命令不存在 | 新开终端，PowerShell 用 Get-Command rebuild，Git Bash 检查 ~/.bashrc 和登录文件。仓库搬迁后重新初始化 |
| PATH 或版本冲突 | 用 Get-Command -All 检查来源。已有不兼容版本需通过原包管理器调整 |
| 缺包或下载中断 | 检查 WinGet、网络和磁盘空间，恢复后仅重跑失败模块。SHA256 不一致时核实上游，不能跳过校验 |
| Session PATH only | 工具仅在当前进程可见。将工具目录加入持久用户 PATH 后重新检查，或由安装模块补齐 |
| Herdr 或 Neovim 安装中断 | 重跑 `rebuild --only packages`。已完成部署但尚未登记 PATH 时会补登记。替换旧目录时会输出同级 `.backup-<标识>` 路径，确认新版本可用后再处理备份 |
| 应用控制拦截 | 由设备管理员审核官方发行物与策略，获准后重新验证，不关闭系统保护 |
| 字体或中文异常 | 运行 `wezterm ls-fonts --text "中文A"`，检查用户字体目录，重开新窗口 |
| GitHub SSH | 检查 `ssh -G github.com` 的 HostName 和 Port。身份覆盖写 ~/.ssh/config.local，保留现有私钥 |
| 代理变化 | Git Bash 执行 dotfiles-proxy，检查手动代理是否优先。未映射时不动订阅 |
| 失败后继续 | 按模块名、路径与退出码处理，重跑 --only 对应模块。中断的 Windows 互斥锁在进程退出时释放 |
