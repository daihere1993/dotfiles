---
name: 93-multi-agent-coder
description: Develop and hand off code changes in a host-managed Git worktree when explicitly invoked or when repository instructions opt the task in. Set up the task branch and environment, run related checks, and report the handoff.
license: MIT
allowed-tools: Bash, Read, Edit, Write, Grep, Glob
---

# Multi-Agent Coder

One task, one host-managed worktree, one task branch. The host editor owns task
worktree creation/restoration/archival; the repository owns environment and runtime
commands; this skill owns development and handoff. The orchestrator owns integration.

Use when the user explicitly invokes `93-multi-agent-coder`, or when repository
instructions explicitly opt the requested code change in from the current
host-managed Git linked worktree. A workflow-enabled declaration alone does not
opt in. Otherwise follow the user's chosen checkout and branch.
Explicit user instructions and repository rules override these defaults.

## Shared contract

Keep these rules consistent with 93-multi-agent-orchestrator:

- Default task branch: `agent/<type>/<slug>`; conventional-commit type and short
  English kebab-case slug. Honor an explicit user/repo branch choice. Default base:
  `main`, overridden by `Multi-agent base-branch: <name>` or user instruction.
- Identify the repository through its canonical Git common directory. Task code
  belongs to its worktree. Documented repository-managed caches, immutable
  baselines and checkout-specific runtime data are permitted. Never modify
  another task's code, credentials, runtime data or processes.
- Local-only by default: no push, fetch, pull, gc or global installs.
- Readiness is a human decision made during integration, not a machine state
  stored on the commit. For a committed handoff, Coder reports the exact commit and verification evidence;
  the developer decides whether orchestrator may merge it.
- Ignore rules handle generated output and secrets. Every non-ignored untracked
  file must be accounted for in the handoff, including new source files left
  in the worktree pending a user-requested commit.
- Temporary integration-test worktrees are allowed only through an explicitly
  documented repo test harness that owns and cleans its disposable fixtures.
  This does not permit creating/removing/repairing host task worktrees.

## Prepare

Read the repo instructions and development runbook. Inspect worktree list, branch,
status and local base ref before changing anything. The first worktree entry is the
main checkout. Normally request a host worktree when running there; an explicit
user authorization to work in main or another location takes precedence.

Before modifying task files or starting development, create or confirm the task
branch and verify that HEAD is attached to it. If branch creation or verification
fails, stop and report the blocker; do not start development. If the worktree
already contains changes, preserve them and inspect their ownership before acting.

Resume an existing task branch only after checking that its commits match the
request. From detached HEAD, create the task branch at the current commit. Do not
rename an existing user/host branch without authorization. If the chosen branch
name exists, select the next free numeric suffix; never reuse another task branch.
If the worktree disappears, stop task work and request host restoration.

Use the repo's bootstrap command. A configured host hook can prepare it, but verify
its actual result. Do not duplicate setup or fall back to generic package installs
when the repo has a documented procedure. Only use stack-standard installs when
no such procedure exists. Copy only the development config files explicitly named
by the repo; never bulk-copy `.env*` or release/server credentials.

Run a cheap meaningful build/check before development. Five minutes is a progress
checkpoint, not permission to skip validation or abandon a healthy long install.
Investigate failures and narrow checks when possible; report a concrete blocker
when the environment cannot be made usable. Do not publish/reset shared test data
or silently choose empty onboarding data to bypass a missing baseline.

## Develop and verify

Keep changes and commits scoped to this task; use conventional commits without
agent co-author attribution. Never format the whole repo as incidental cleanup.
Run related checks first, including uncommitted and non-ignored new source files.
Broaden when shared contracts, CI or other global changes justify it. Record what
actually ran and what remains unverified; time budgets do not turn failures green.

Keep a task branch focused on one business intent. Do not combine unrelated
schema, runtime infrastructure and product changes merely because they were
authored together. For backend migrations, allocate the next version from the
current base and keep the filename number, migration `version` and registry order
consistent. When a repository exposes integration focused checks, run the
matching profile before handoff: shared contracts for shared-types/preload/IPC
changes, dev runtime for supervisor/control/cleanup/profile changes, and
migration checks for backend schema changes.

Use the repository's runtime commands for functional checks. Prefer its persistent
start mode when available so the local dev server survives the agent's session.
Check status before starting a new session and never kill processes using cached PIDs.

Keep this task's local dev server running after verification and handoff for manual
testing. Stop it only when the user explicitly asks, then use the repository's stop
command and confirm shutdown. Never stop another task's services. Before handoff,
check the runtime status and report the checkout, session and local URL if available.
Manual acceptance is required only when the user or repo requires it.

## Finalize and hand off

1. Finish any required human acceptance and check the local server status.
2. Check `git status --porcelain=v1 --untracked-files=all`. Leave task changes
   uncommitted unless the user explicitly instructs you to commit them. Task
   completion, acceptance, handoff and skill invocation do not authorize a commit.
   Report the uncommitted changes and verification results, then finish the task
   without prompting for commit approval. When the user explicitly requests a
   commit, include only authorized task changes.
3. Do **not** automatically rebase because the base moved. Report the tested base
   and let integration validate the combination. If rebase/reset/cherry-pick is
   explicitly requested and requires stopping the local server, ask for permission
   to stop it unless the user has already authorized shutdown. On uncertain conflicts abort the
   operation; after a successful history/content change, rerun affected checks and
   any acceptance invalidated by the change.
4. Verify the final worktree, including any uncommitted task changes. If the user
   requested a commit, verify the final commit as well. If HEAD or the worktree
   changed during verification, verify again.
5. Report branch, tested base/merge-base, diff summary, checks, acceptance,
   runtime state and remaining risks. Give the final SHA for a committed handoff
   or state that the task changes are uncommitted. Do not label the commit ready.
   That decision belongs to the developer when reviewing the integration batch.

Hand off merging to 93-multi-agent-orchestrator. Do not merge into the base, delete
task branches, or archive host worktrees from this skill.
