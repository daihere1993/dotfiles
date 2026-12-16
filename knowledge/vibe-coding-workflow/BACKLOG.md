# 实践反馈与待验证事项

## 已验证 · Codex 共享工作区写入与交接（2026-12-16）

独立 Worker 在已有未提交迁移的工作区中新增 Skill Manager 和部署参考，仅在共享规则追加一条入口。主会话核对文件、构建和用户级发现。另一个独立会话正确区分全局 Skill 修改、项目 Skill 创建和普通代码审查。此结果不覆盖 Orca 写入或跨工作树回传。

## 待验证 · Orca 写入与交接

下一次 Orca 有获准的实质变更时，核对 Worker 基线、写入范围和回传差异。若使用新工作树，先确认所需 Skill 和知识已进入该基线。

## 待验证 · 跨会话恢复

在后续新会话中检查能否从 README 定位上次决策及未结事项，避免依赖 Home 聊天历史。若发现重复记录，保留一个权威条目并改用链接。

## 已验证 · Orca 本地只读闭环（2026-12-16）

在 Home 请求中未给出 Skill 名称，Bot 报告已按 SOUL.md 读取 Architect。受管 Worker 在现有 dotfiles 工作区独立执行，dispatch `ctx_a4302383f7ce` 状态 succeeded。Bot 收到 worker_done 并回报规则首行及 HEAD，均与本地核对一致。该测试证明独立执行与结果送达，未证明文件系统隔离或历史完全不可见。

## 已验证 · 项目发现与全局分发（2026-12-16）

Codex skills/list 在 dotfiles 列出六个 user Skill 和一个 repo Architect，在父目录仅列出六个个人全局 Skill。Home Manager 构建产物包含四组各六个全局链接。Orca Home 重新读取 SOUL.md 后报告正确的项目路径和审查 Skill。

## 待验证 · Break-Free 跨客户端元数据

Codex 能发现 93g-break-free，skill-creator 的通用校验器拒绝既有的 disable-model-invocation、icon 和 color 扩展字段。保留现有手动触发约束，变更前先验证使用这些字段的客户端。
