# Windows 上的 Clash Verge 增强配置

默认保留本机配置。只有在本机 `local.json` 中指定两个已有增强配置的 UID 和代理组后，重建才会同步规则。示例中的 UID 和组名需要替换为本机值。

```json
{
  "Clash": {
    "MergeUid": "m1",
    "RulesUid": "r2",
    "ProxyGroup": "我的代理组"
  }
}
```

在 Clash Verge 中为目标订阅选择专用的 merge 和 rules 增强配置。可在 `%APPDATA%\io.github.clash-verge-rev.clash-verge-rev\profiles.yaml` 核对 UID。不要将该文件复制进仓库或日志。重建只读取索引来核对类型与文件名，不会自动改绑任何订阅。

关闭增强配置编辑器，先执行 `rebuild --dry-run`。确认两个目标文件后执行 `rebuild`，再在客户端重新加载配置。两个增强文件的内容将由仓库模板接管。其他增强内容请放在独立配置中。代理组名称必须在目标订阅中有效，不能包含逗号或换行。

校验依赖 PATH 中的 Python 3.11+ 和 PyYAML。缺少索引、文件、依赖或映射不唯一时拒绝写入。恢复时先移除本机 Clash 映射，保留现场文件，将对应的 `.dotfiles-时间戳` 备份改回原名，再重新加载。此模块不修改 TUN、系统代理或订阅地址。
