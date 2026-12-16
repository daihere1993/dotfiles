---
name: 93g-skill-manager
description: 'Create, edit, rename, move, retire, install or validate personal global (93g-) and project (93p-) Skills. Exclude ordinary Skill invocation and management of upstream, plugin or system Skills.'
---

# Manage personal Skills

Apply this workflow once, including when updating this manager. Never invoke it recursively through a routing rule or authoring helper.

## Locate the owner

- Use `ai-agent/skills/93g-<name>/` in the active dotfiles checkout for reusable personal workflows. Follow [dotfiles discovery and deployment](references/dotfiles.md) even when working from another repository.
- Use `.agents/skills/93p-<name>/` in the intended project for workflows tied to its conventions or resources. Keep them local. Resolve ambiguous ownership before changing visibility.
- Read applicable instructions and inspect pending changes in each affected repository. Check both scopes and installed entries for duplicate names, overlapping triggers and unrelated files. Prefer extending a matching Skill. Preserve unrelated work and resolve conflicting ownership before overwriting anything.

## Change the source

Use `skill-creator` when available for authoring and validation, keeping the paths above. Match the directory and YAML `name` exactly. After the prefix use lowercase ASCII letters and digits in single-hyphen-separated words. Give `SKILL.md` a nonempty `description` of at most 1024 characters with clear triggers and exclusions. Keep resources relative and load detailed guidance on demand.

For a rename or scope change, move the entire bundle, adjust the prefix and metadata, and check that dependencies work at the destination. Remove project-specific assumptions before promoting a Skill. For retirement, confirm the precise owned bundle and remove its active routes. Preserve the old source until its replacement validates or retirement is authorized.

Search affected repositories for old names, paths and explicit calls in rules, other Skills, documentation, scripts and tests. Where authorized, include known external callers such as an Orca bot’s `SOUL.md`. Update authorized consumers together. Report external references outside the granted scope. Leave generated files to their generators. Keep staging, commits and deployment within the user's authorization.

## Verify

Run the owning repository's checks and available Skill validator. Resolve referenced files and exercise changed behavior safely. Compare a realistic matching request with a nearby request that should select another Skill or none. Trace calls between Skills to detect cycles. Check for stale references and inspect the final diff. Where possible, check discovery in fresh sessions inside the target project and in an unrelated project. A project Skill should appear only in the former and a global Skill in both. Report source changes, checks, live installation status and any unverified steps separately.
