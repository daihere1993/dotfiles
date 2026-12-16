# Global Skill deployment

Resolve an installed personal Skill directory (including Windows junctions) back to its checkout. On macOS check `~/.dotfiles`. On Windows inspect the active rebuild configuration or the target of an existing managed directory. Verify the Git root, `ai-agent/skills/` and platform configuration. If checkouts disagree, identify the intended deployment source before writing. Avoid editing installed copies or assuming the current project owns global Skills.

From dotfiles run `bash tests/shell/test-skill-metadata.sh` (Git Bash on Windows). It covers both scopes in this checkout only. Project Skills require no rebuild.

- **macOS** — `home.nix` discovers direct child directories and links to the live checkout. Existing linked content edits are visible immediately. For directory additions, removals or renames, check Git visibility with `git ls-files -- ai-agent/skills`. The Git flake omits untracked additions. Include new files in the index only when authorized. Run a full `rebuild` for link changes. The macOS `--only agents` option updates agent tools.
- **Windows** — `platforms/windows/files.ps1` synchronizes Skill directories and copies shared rules. Run `rebuild --only agents` in Git Bash for installation, directory changes or rule updates. Let the synchronizer handle its registry and stale managed links.

Check each of `~/.agents/skills`, `~/.claude/skills`, `~/.cursor/skills` and `~/.zcode/skills`. Verify the target and readable `SKILL.md` for the new ID and absence of old managed entries, including dangling links. Preserve unrelated entries. Distinguish verified filesystem state from loader discovery.
