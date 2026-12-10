---
name: commit-code
description: 'Execute git commit with conventional commit message analysis, intelligent staging, and message generation. Use when user asks to commit changes, create a git commit, or mentions "/commit". Supports: (1) Auto-detecting type and scope from changes, (2) Generating conventional commit messages from diff, (3) Interactive commit with optional type/scope/description overrides, (4) Intelligent file staging for logical grouping'
license: MIT
allowed-tools: Bash
---

# Git Commit with Conventional Commits

## Overview

Create standardized, semantic git commits using the Conventional Commits specification. Analyze the actual diff to determine appropriate type, scope, and message.

## Conventional Commit Format

```
<type>[optional scope]: <description>

[optional body]

[optional footer(s)]
```

## Commit Types

| Type       | Purpose                        |
| ---------- | ------------------------------ |
| `feat`     | New feature                    |
| `fix`      | Bug fix                        |
| `docs`     | Documentation only             |
| `style`    | Formatting/style (no logic)    |
| `refactor` | Code refactor (no feature/fix) |
| `perf`     | Performance improvement        |
| `test`     | Add/update tests               |
| `build`    | Build system/dependencies      |
| `ci`       | CI/config changes              |
| `chore`    | Maintenance/misc               |
| `revert`   | Revert commit                  |

## Breaking Changes

```
# Exclamation mark after type/scope
feat!: remove deprecated endpoint

# BREAKING CHANGE footer
feat: allow config to extend other configs

BREAKING CHANGE: `extends` key behavior changed
```

## Workflow

### 1. Analyze Diff

```bash
# If files are staged, use staged diff
git diff --staged

# If nothing staged, use working tree diff
git diff

# Also check status
git status --porcelain
```

### 2. Stage Files (if needed)

If nothing is staged or you want to group changes differently:

```bash
# Stage specific files
git add path/to/file1 path/to/file2

# Stage by pattern
git add *.test.*
git add src/components/*

# Interactive staging
git add -p
```

**Never commit secrets** (.env, credentials.json, private keys).

### 3. Generate Commit Message

Read the `AGENTS.md` at the root of the repository receiving the commit, if present.
Choose the commit message language in this order:

1. The language the user explicitly requests for this commit.
2. The commit message language explicitly specified in that repository's `AGENTS.md`.
3. The project working language explicitly specified in that repository's `AGENTS.md`.
4. English.

Apply the selected language to the description and body. Keep Conventional
Commits types and standard trailer keys in their standard form.

Analyze the diff to determine:

- **Type**: What kind of change is this?
- **Scope**: What area/module is affected?
- **Description**: One-line summary of what changed (present tense, imperative mood, <72 chars)

### 4. Execute Commit

```bash
# Single line
git commit -m "<type>[scope]: <description>"

# Multi-line with body/footer
git commit -m "$(cat <<'EOF'
<type>[scope]: <description>

<optional body>

<optional footer>
EOF
)"
```

## Best Practices

- One logical change per commit
- Present tense: "add" not "added"
- Imperative mood: "fix bug" not "fixes bug"
- Reference issues: `Closes #123`, `Refs #456`
- Keep description under 72 characters

## Commit Attribution

- NEVER add a `Co-authored-by` trailer to a commit message.
- NEVER add attribution for an AI agent, assistant, editor, or tool to a commit message.
- When reusing, amending, or rewriting an existing message, remove any such attribution before committing.
- Before running `git commit`, inspect the complete message and verify that it contains no prohibited attribution.
- After committing, verify the stored message with `git log -1 --format=%B`.

### Cursor agent attribution

Cursor may inject `Co-authored-by: Cursor <cursoragent@cursor.com>` when
`attribution.attributeCommitsToAgent` is `true` in `~/.cursor/cli-config.json`.
`git commit` and `git commit --amend` both get the trailer re-added through
the agent shell.

Prefer keeping `attributeCommitsToAgent` and `attributePRsToAgent` set to
`false`. If a commit still needs rewriting without attribution, use
`git commit-tree` instead of `git commit`:

```bash
TREE=$(git rev-parse 'HEAD^{tree}')
PARENT=$(git rev-parse 'HEAD^')
NEW=$(git commit-tree "$TREE" -p "$PARENT" -m "$(cat <<'EOF'
<type>[scope]: <description>

<optional body>
EOF
)")
git update-ref refs/heads/<branch> "$NEW"
```

## Git Safety Protocol

- NEVER update git config
- NEVER run destructive commands (--force, hard reset) without explicit request
- NEVER skip hooks (--no-verify) unless user asks
- NEVER force push to main/master
- If commit fails due to hooks, fix and create NEW commit (don't amend)
