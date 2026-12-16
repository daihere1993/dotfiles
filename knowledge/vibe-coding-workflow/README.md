# Vibe Coding Workflow

从这里恢复上下文。先看当前问题对应的 [待办](BACKLOG.md)，再按主题查 [决策](DECISIONS.md) 和 [提交记录](CHANGELOG.md)。核对当前分支、未提交差异和实际安装位置，尤其是新会话或切换工作树之后。

## 从讨论到交付

| 角色或 Skill | 入口与交付边界 |
| --- | --- |
| 93p-vibe-coding-workflow-architect | 负责工作流本身的设计、反馈和验收。先澄清目标与跨规则影响，方案确认后委派实质实现，自己维护授权范围内的知识。 |
| Worker | 新会话接收限定目录、基线、目标、权限和验收条件。回传状态、文件、验证证据、风险和待决问题。共享目录时避免并发修改同一文件。 |
| [93g-skill-manager](../../ai-agent/skills/93g-skill-manager/SKILL.md) | 管理个人 Skill 的创建、修改、迁移和退役，检查作用域、引用、安装与触发行为。普通调用不启用。 |
| 93g-brainstorming | 产品或功能存在未定设计时收敛方案。已有明确验收条件时可直接执行。 |
| 93g-break-free | 手动选择架构优先的重构模式，评估是否放弃兼容或迁移。 |
| 93g-multi-agent-coder | 显式调用或仓库启用后，在宿主管理的工作树中准备分支、实现、验证和交接。提交需明确请求，合并留给集成方。 |
| 93g-code-review | 参与设计或实现的会话优先找独立审查者。指定审查者直接审查，避免递归委派。修复需要授权并复验。 |
| 93g-git-commit | 用户要求提交时检查范围、组织暂存并按约定生成提交信息。 |
| 93g-multi-agent-orchestrator | 显式要求集成或仓库声明流程时发现已提交候选，确认批次后串行集成、验证，只清理获准且验证通过的资源。 |

普通委派不自动进入批量集成。集成脚本位于 [Orchestrator 目录](../../ai-agent/skills/93g-multi-agent-orchestrator/scripts/)。agent_orchestrator.py 处理集成流程，integration_lock.py 和 with-integration-lock.py 提供锁及命令包装。避免在同一锁内嵌套调用。

## 规则和加载路径

全局能力（93G）使用 `93g-`，项目能力（93P）使用 `93p-`。后者只放在仓库的 [.agents/skills](../../.agents/skills/)，不分发到用户目录。

- [共享规则](../../ai-agent/AGENTS.md) 要求默认中文、修复前先端到端复现、重视 UI 和测试质量、提交不加 Agent 联署、禁止手改生成文件和 CHANGELOG.md。管理员认证使用安全系统对话框。
- [home.nix](../../home.nix) 将规则链接到 Codex、Claude、Pi、ZCode，扫描 [skills](../../ai-agent/skills/) 一级目录并链接到 .agents、.claude、.cursor、.zcode 各自的 skills 下。[Windows 同步](../../platforms/windows/files.ps1) 复制规则并同步 Skill 目录。新增目录要进入 Git 才能随常规 Git flake 部署。
- Orca 专用 Bot 在本机 ~/.orca/bots/vibe-coding-workflow-architect/SOUL.md 指定每次请求应用 Architect，必要时直读 ~/.dotfiles/.agents/skills/93p-vibe-coding-workflow-architect/SKILL.md。迁移 Bot 时恢复此入口和默认只读约束。共享规则不强制其他会话加载。
- Orca 依当前 orca-cli 和 orchestration 指南选定项目工作区，派发受管 Worker，按 dispatch ID 匹配完成通知。其他宿主优先独立 Sub-agent，关闭历史继承。无法隔离或收回结果时告知用户并暂停实现。

## 维护

确认方案时更新决策，收到反馈时更新待办，验收后修订现状。每个事实只在对应文档维护一份。工作流提交后从仓库根目录运行 `scripts/generate-workflow-changelog.sh`，另查 `git log -- home.nix platforms/windows/files.ps1` 追溯安装变化。只在授权范围内写入。
