# Code Review

本 Skill 基于 [Code Review Expert](https://github.com/sanyuan0704/sanyuan-skills/tree/main/skills/code-review-expert) 实现，并将名称调整为 `93-code-review`。

默认情况下，参与过本次开发的对话会尝试启动独立审查，干净的审查对话会直接执行。也可以显式指定模式。

- `$93-code-review Independent Review 审查暂存区` 在当前工作目录、分支和工作树中启动新会话，不传递开发对话历史。
- `$93-code-review Direct Review` 在当前对话中审查，沿用原有流程。

独立审查优先使用当前 Orca 会话的调度能力，其他环境优先使用原生子代理。无法独立执行时会说明原因，等待你决定是否直接审查。审查期间请避免同时修改同一批文件。结果会回到原对话，确认修复范围后优先由同一审查者修复并测试。

独立审查会在启动前记录审查范围的指纹，接收报告和修复前再次核对。校验失败或范围发生变化时会暂停并说明原因。审查暂存区后，默认只修改工作区，保留原有暂存内容。若修复与未暂存改动冲突，会先报告冲突文件。
