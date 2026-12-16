---
name: 93-code-review
description: "Independent or direct expert code review of current git changes with a senior engineer lens. Applies repository-specific review policies, detects SOLID violations, security risks, and proposes actionable improvements."
---

# Code Review

## Overview

Perform a structured review of the current git changes with focus on SOLID, architecture, removal candidates, and security risks. Default to review-only output unless the user asks to implement changes.

## Severity Levels

| Level | Name | Description | Action |
|-------|------|-------------|--------|
| **P0** | Critical | Security vulnerability, data loss risk, correctness bug | Must block merge |
| **P1** | High | Logic error, significant SOLID violation, performance regression | Should fix before merge |
| **P2** | Medium | Code smell, maintainability concern, minor SOLID violation | Fix in this PR or create follow-up |
| **P3** | Low | Style, naming, minor suggestion | Optional improvement |

## Workflow

### Choose execution mode once

- A designated reviewer always runs **Direct Review** (steps 1–7 here, then return to the caller). Never delegate again.
- Otherwise honor explicit **Direct Review** (steps 1–8 here) or **Independent Review**. By default, choose independent if this chat designed, implemented, debugged or directed the changes in scope. Run directly in a clean review chat. If participation is unclear, prefer independence.
- For independent review, check live capabilities and permissions. In an Orca-managed session prefer [Orca orchestration](references/orca.md). Elsewhere prefer native sub-agents. Installation alone does not establish session ownership. Use another verified isolated route if needed. If isolation, shared checkout or result delivery cannot be ensured, explain the blocker and ask before switching to direct review.

#### Independent Review

1. Record the absolute working directory, worktree root, branch (or detached HEAD), HEAD and requested scope. Capture the scope fingerprint below before launching. Start one fresh conversation without inherited chat history, session resumption or automatic worktree creation (e.g. Codex spawn_agent with fork_turns="none" when supported). Save its handle for follow-up. Never use a “latest session” selector.
2. Send only the checkout coordinates, scope and fingerprint, user requirements, applicable constraints and return channel with this brief. Exclude development history, proposed findings and implementation rationale.

   > You are the designated reviewer. Use 93-code-review in Direct Review mode. Verify the directory, checkout and scope fingerprint before reviewing and again before returning the report. Return a blocker on mismatch or capture failure. Read local instructions, diffs and related code yourself. Review read-only. Return the complete step 7 report or a blocker to the caller, then stop. Do not delegate, edit or ask the user directly.

3. Wait for the actual report and recheck the checkout and fingerprint before accepting it. Relay findings with numbering, evidence and limitations intact in this chat, then perform step 8 here. Keep the reviewer available. Resolve scope questions here and relay answers. Never treat failed delivery as a clean review.
4. Only after confirmation, send the original scope and fingerprint, approved finding IDs and constraints to the same reviewer (e.g. Codex followup_task). If unavailable, disclose the loss and give a fresh isolated agent the approved findings and scope as a fix task. If isolation fails, ask before fixing locally. Have the fixer reproduce the issues, recheck the checkout and original fingerprint immediately before editing, fix only approved items under the safeguards below and run relevant tests. Report changes, commands, outcomes and remaining gaps here.

#### Scope verification

- From the worktree root, fingerprint unstaged changes with `git diff --no-ext-diff --no-textconv --binary --full-index -- <pathspecs> | git hash-object --stdin`. For staged changes add `--cached` to the diff command. Omit pathspecs for the entire tree. Use the same options and paths on every check. Enable `pipefail` and check success of the full pipeline.
- For commit ranges record the resolved endpoint IDs and range operator. For included untracked files also compare the sorted list of paths, modes and content hashes, including symlink targets. Re-enumerate on every check.
- If verification fails or the checkout or scope changes, stop and report the affected scope. Review the updated scope before relying on findings or applying fixes.

#### Fix safeguards

Preserve existing user edits and leave fixes unstaged unless explicitly asked to stage them. For staged reviews, read the reviewed version from the index and compare it with the working copy of each target before editing. If unstaged edits overlap the fix or cannot be safely separated, stop and report the conflicting paths. Otherwise apply only the approved edits to the working copy. Verify both the staged and unstaged diffs afterward and report where the fixes reside.

### 1) Preflight context

- Review without modifying files. Use `git status -sb`, `git diff --stat`, and `git diff` by default. For explicit staged or commit scopes use the corresponding diff and stat instead (e.g. `git diff --cached` or `git diff <range>`).
- If needed, use `rg` or `grep` to find related modules, usages, and contracts.
- Identify entry points, ownership boundaries, and critical paths (auth, payments, data writes, network).

**Edge cases:**
- **No changes**: If the default unstaged diff is empty and no scope was specified, inform user and ask if they want to review staged changes or a specific commit range.
- **Large diff (>500 lines)**: Summarize by file first, then review in batches by module/feature area.
- **Mixed concerns**: Group findings by logical feature, not just file order.

#### Repository-specific review policies

- Read the applicable repository and directory AGENTS.md instructions for the reviewed paths. Follow their explicit links to review policies, loading only the applicable sections.
- Apply those checks alongside this checklist, including repository-defined blocking conditions, evidence and deployment reminders. Use the existing severity and findings format.
- In the summary, report triggered policies, checks performed and any missing evidence. Never infer a live environment is ready from a code review. If a referenced policy is unavailable, report the gap.
- If no custom policy is declared, continue the standard review. Do not require a policy file or import another repository's rules.

### 2) SOLID + architecture smells

- Load `references/solid-checklist.md` for specific prompts.
- Look for:
  - **SRP**: Overloaded modules with unrelated responsibilities.
  - **OCP**: Frequent edits to add behavior instead of extension points.
  - **LSP**: Subclasses that break expectations or require type checks.
  - **ISP**: Wide interfaces with unused methods.
  - **DIP**: High-level logic tied to low-level implementations.
- When you propose a refactor, explain *why* it improves cohesion/coupling and outline a minimal, safe split.
- If refactor is non-trivial, propose an incremental plan instead of a large rewrite.

### 3) Removal candidates + iteration plan

- Load `references/removal-plan.md` for template.
- Identify code that is unused, redundant, or feature-flagged off.
- Distinguish **safe delete now** vs **defer with plan**.
- Provide a follow-up plan with concrete steps and checkpoints (tests/metrics).

### 4) Security and reliability scan

- Load `references/security-checklist.md` for coverage.
- Check for:
  - XSS, injection (SQL/NoSQL/command), SSRF, path traversal
  - AuthZ/AuthN gaps, missing tenancy checks
  - Secret leakage or API keys in logs/env/files
  - Rate limits, unbounded loops, CPU/memory hotspots
  - Unsafe deserialization, weak crypto, insecure defaults
  - **Race conditions**: concurrent access, check-then-act, TOCTOU, missing locks
- Call out both **exploitability** and **impact**.

### 5) Code quality scan

- Load `references/code-quality-checklist.md` for coverage.
- Check for:
  - **Error handling**: swallowed exceptions, overly broad catch, missing error handling, async errors
  - **Performance**: N+1 queries, CPU-intensive ops in hot paths, missing cache, unbounded memory
  - **Boundary conditions**: null/undefined handling, empty collections, numeric boundaries, off-by-one
- Flag issues that may cause silent failures or production incidents.

### 6) Documentation consistency

Determine whether the reviewed change alters any documented contract:

- user-visible behavior
- public API, IPC, CLI, configuration, or environment variables
- persisted data format or migration behavior
- architecture, ownership, or dependency boundaries
- build, test, deploy, backup, restore, or release procedures
- repository-specific engineering policies

Read the repository's documentation map and current authoritative document when available. Report a documentation-drift finding only when an existing current document would become wrong, misleading, or omit a required action.

Do not require documentation changes for behavior-preserving refactors, tests-only changes, formatting, private implementation details, generated files, changelogs, or historical design documents unless the repository explicitly defines otherwise. Prefer updating one authoritative document over synchronizing duplicated prose.

Classify drift severity by impact: incorrect recovery, security, deployment, or data-loss instructions can block merge; a missing non-critical usage note is normally lower severity.

### 7) Output format

Structure your review as follows:

```markdown
## Code Review Summary

**Files reviewed**: X files, Y lines changed
**Overall assessment**: [APPROVE / REQUEST_CHANGES / COMMENT]

---

## Findings

### P0 - Critical
(none or list)

### P1 - High
1. **[file:line]** Brief title
  - Description of issue
  - Suggested fix

### P2 - Medium
2. (continue numbering across sections)
  - ...

### P3 - Low
...

---

## Removal/Iteration Plan
(if applicable)

## Additional Suggestions
(optional improvements, not blocking)
```

**Inline comments**: Use this format for file-specific findings:
```
::code-comment{file="path/to/file.ts" line="42" severity="P1"}
Description of the issue and suggested fix.
::
```

**Clean review**: If no issues found, explicitly state:
- What was checked
- Any areas not covered (e.g., "Did not verify database migrations")
- Residual risks or recommended follow-up tests

### 8) Next steps confirmation

After presenting findings, ask user how to proceed:

```markdown
---

## Next Steps

I found X issues (P0: _, P1: _, P2: _, P3: _).

**How would you like to proceed?**

1. **Fix all** - I'll implement all suggested fixes
2. **Fix P0/P1 only** - Address critical and high priority issues
3. **Fix specific items** - Tell me which issues to fix
4. **No changes** - Review complete, no implementation needed

Please choose an option or provide specific instructions.
```

**Important**: Do NOT implement any changes until user explicitly confirms. This is a review-first workflow.

## Resources

### references/

| File | Purpose |
|------|---------|
| `solid-checklist.md` | SOLID smell prompts and refactor heuristics |
| `security-checklist.md` | Web/app security and runtime risk checklist |
| `code-quality-checklist.md` | Error handling, performance, boundary conditions |
| `removal-plan.md` | Template for deletion candidates and follow-up plan |
