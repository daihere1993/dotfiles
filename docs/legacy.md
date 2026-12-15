# macOS configuration reference

See [macOS migration](macos.md) before applying this configuration.
This reference describes the Apple Silicon side of the shared repository.
nix-darwin manages the system,
Home Manager manages user configuration, and Git records content history.

The repository does not manage credentials, private keys, sessions, vendor
databases, project-level Agent files, or Cursor User Rules.

## Codex CLI with GLM

After cloning the repository, run `./scripts/bootstrap.sh` to install Codex CLI
and the `glm` profile. The full path is required for the first bootstrap because
the short launch commands are installed afterward. Bootstrap and rebuild create
`~/.dotfiles/.local/secrets/glm-api-key` as an empty file with permissions
`0600` if it is missing. Open the file and paste your GLM API key on a single
line. Git ignores the file, and Codex reads it at runtime, so you can start
`cog` as soon as you save the key.

- `cog` starts the saved GLM model. A new profile defaults to GLM 5.3 Flash.
- `cog -m glm-5.4` starts GLM 5.4.
- `cogw` starts GLM in a Codex worktree.

**Use only in trusted environments.** `cog`, `cogw`, `co` and `cow` bypass
Codex approvals and sandboxing. `cc` skips Claude permission checks.
Use ordinary `codex` and `claude` for normal permissions.

On rebuild, Home Manager replaces its old GLM profile symlink with a writable
`~/.codex/glm.config.toml` initialized from `codex.nix`. Use `/model` to save
the default model and reasoning effort. Later rebuilds preserve the local
profile. To restore the dotfiles defaults, move the local profile aside and
rebuild.

If migrating an older manual setup, back up and move aside its GLM profile
before rebuilding to initialize it from dotfiles. Remove the old
`[model_providers.ZAI]` definition from `~/.codex/config.toml` if it contains an
inline token. If a standalone CLI shadows the managed CLI, move its launchers
out of `~/.local/bin` and open a new terminal.

## First installation

Clone the repository, then run:

```sh
./scripts/bootstrap.sh
```

Bootstrap verifies Apple Silicon macOS and Xcode Command Line Tools, installs
multi-user Nix when needed, links the checkout at `~/.dotfiles`, writes the
machine-local identity, activates nix-darwin, and archives legacy deployment
state after a successful switch.

`~/.dotfiles` must either be absent or already resolve to this checkout.
Bootstrap refuses regular files, directories, broken links, and links to other
locations. Agent vendor and GitHub authentication remain manual.

## Daily use

Apply tracked configuration with:

```sh
rebuild
```

Home Manager installs global `bootstrap` and `rebuild` launchers that resolve
the registered checkout through `~/.dotfiles` from any directory.

Rebuild checks npm for a newer stable Codex CLI release. It builds and checks the
candidate before updating the tracked version and hash in `packages/codex.nix`,
leaving the change for manual review and commit.
After the system switch, rebuild updates existing native Claude Code and Cursor
CLI installations in `~/.local/bin` and the Pi npm package under `/opt/homebrew`.
Agent update failures are reported and do not stop the configuration rebuild.
Use `rebuild --skip-agent-updates` to apply configuration without
checking for agent updates.

Run validation or formatting directly:

```sh
nix flake check
nix fmt
```

Nix generations provide system rollback. Git provides content history. The old
`dot` CLI, doctor, per-platform apply, dry-run planner, conflict backups, event
stream, and custom rollback are no longer available.

## Zsh

Home Manager generates Zsh configuration from `zsh.nix`, `home/config/aliases.sh`
and `home/config/starship.toml`. Do not edit the generated `~/.zshrc`, `~/.zprofile`, or `~/.zshenv`
files. Change the tracked sources, validate them, then rebuild:

```sh
nix flake check
rebuild
```

Open a new terminal or run `exec zsh` after a successful rebuild. Home Manager
enables completion, autosuggestions, syntax highlighting, shared deduplicated
history, and the Starship prompt. Oh My Zsh, Powerlevel10k, NVM, pyenv, and
hand-written tool paths are intentionally not loaded.

Each new interactive zsh checks whether the Clash Verge mixed port at
`127.0.0.1:7897` accepts connections. When it does, zsh exports HTTP and HTTPS
proxy variables for its commands. When the port is unavailable, zsh clears any
inherited variables pointing to that proxy. After starting or stopping Clash
Verge, open a new terminal or run `exec zsh` to check again.

Add executables needed by every project to `home.packages`. Put project-only
tools in that project's flake or development shell. Use `home.sessionPath` only
for a stable external path that Nix cannot provide. Put shell initialization in
`zsh.nix` or a focused managed script instead of editing generated
files. For machine-local environment variables, aliases, or other shell
overrides, create an untracked file:

```sh
mkdir -p ~/.config/zsh
```

```text
~/.config/zsh/local.inc
```

Home Manager sources it from the generated `~/.zshrc` when the file exists.
Rebuild does not create, replace, back up, or delete it.

Store the Cursor API key in the login keychain as an application password with
service `nok-cursor-api-key` and account equal to the macOS username. Create or
update it through Keychain Access so the value never appears in a command-line
argument, Git, the Nix store, or logs. A shell preserves an inherited non-empty
`CURSOR_API_KEY`; otherwise it silently queries that keychain item. Cursor CLI
uses its file credential backend so API-key authentication does not depend on a
separate saved-login item in the macOS keychain.

Home Manager force-replaces existing `~/.zshrc`, `~/.zprofile`, and `~/.zshenv`
files during activation. Rebuild does not back them up. Copy any content you
still need before the first rebuild. After activation, a Nix rollback restores
an earlier managed generation, not the hand-written files that preceded Home
Manager ownership.

## Neovim

Home Manager installs Neovim and its base command-line dependencies. It links
`~/.config/nvim` to the writable configuration at
`~/.dotfiles/home/config/nvim`, so editing either path changes the repository
working tree immediately.

Edits to tracked files under `home/config/nvim/` do not require a rebuild. Add, remove, or
rename files in Git before rebuilding so the flake can see them. Changes to the
Neovim package, dependencies, or Home Manager declarations require:

```sh
rebuild
```

Plugins, Mason tools, Treesitter parsers, caches, and state remain under the
standard XDG data, cache, and state directories. They are not part of the
dotfiles repository. Nix generations roll back packages and link declarations;
use Git to restore Neovim configuration content.

The initial migration preserves the existing Neovim configuration and plugin
lock file without cleaning up or upgrading them.

## Homebrew and WezTerm

nix-homebrew pins the native Apple Silicon Homebrew installation at
`/opt/homebrew`. The first rebuild migrates an existing standard installation
into nix-homebrew management. nix-darwin then installs WezTerm from the
`wezterm` cask.

Homebrew uses an incremental policy: each rebuild installs missing declared
packages but keeps formulae, casks, and taps installed manually. Apply changes
with the standard rebuild command:

```sh
~/.dotfiles/scripts/rebuild.sh
```

## Machine identity

Bootstrap writes `.machine.nix` in the checkout:

```nix
{
  username = "example";
  homeDirectory = "/Users/example";
  nixSystem = "aarch64-darwin";
}
```

The file is ignored by Git and must not be copied between machines. Bootstrap
derives its values from the macOS account database instead of `USER` or `HOME`.
Rebuild passes its absolute path to Nix through `DOTFILES_MACHINE` and evaluates
the local configuration with `--impure`.

## Agent rules and skills

Shared rules live at `ai-agent/AGENTS.md`. Home Manager creates
out-of-store links for each supported Agent:

```text
~/.codex/AGENTS.md   -> ~/.dotfiles/ai-agent/AGENTS.md
~/.claude/CLAUDE.md  -> ~/.dotfiles/ai-agent/AGENTS.md
~/.pi/agent/AGENTS.md -> ~/.dotfiles/ai-agent/AGENTS.md
~/.zcode/AGENTS.md   -> ~/.dotfiles/ai-agent/AGENTS.md
```

Cursor global User Rules remain a product setting and have no managed file.

Every direct child of `ai-agent/skills/` is a managed local skill. A
skill ID may contain lowercase ASCII letters, digits, and hyphens, and the
directory must contain `SKILL.md`. Each skill is linked individually:

```text
~/.agents/skills/<skill-id>  -> ~/.dotfiles/ai-agent/skills/<skill-id>
~/.claude/skills/<skill-id>  -> ~/.dotfiles/ai-agent/skills/<skill-id>
~/.cursor/skills/<skill-id>  -> ~/.dotfiles/ai-agent/skills/<skill-id>
~/.zcode/skills/<skill-id>  -> ~/.dotfiles/ai-agent/skills/<skill-id>
```

Editing an existing rule or skill takes effect immediately. Adding, removing,
or renaming a skill requires tracking the change before rebuilding:

```sh
git add ai-agent/skills/<skill-id>
rebuild
```

Dotfiles owns only skill IDs present in this repository. A rebuild force-replaces
same-name files and links without backup. If a managed skill path already exists
as a real directory, back it up and move it aside before rebuilding. Unrelated local
skills stay untouched. External skills and per-platform skill profiles are not
supported.

## Git and SSH

Home Manager generates Git and SSH configuration. Git reads `home/config/git.inc`
before the local Git include. The following optional files remain user-owned
and their respective tools load them at runtime.

```text
~/.config/git/local.inc
~/.config/zsh/local.inc
~/.ssh/config.local
```

GitHub SSH uses `ssh.github.com:443` in the managed SSH configuration. When
Clash Verge runs in TUN mode with fake-ip DNS, Git also needs matching Clash
profile enhancements. Tracked merge and rules templates live at
`home/config/clash-verge/`. Rebuild runs `scripts/sync-clash-verge.sh`, which
symlinks the merge file and renders the rules template into the Clash Verge
profiles directory when that application is installed.

Machine-local Clash Verge profile UIDs and the proxy group name stay in an
untracked file:

```sh
mkdir -p ~/.config/clash-verge
```

```text
~/.config/clash-verge/local.inc
```

```sh
CLASH_VERGE_MERGE_UID=ExampleMerge
CLASH_VERGE_RULES_UID=ExampleRules
CLASH_VERGE_PROXY_GROUP='My Proxy'
# Optional, space-separated. Omit to preserve every subscription binding.
CLASH_VERGE_REMOTE_UIDS='ExampleRemoteOne ExampleRemoteTwo'
```

Without a mapping, sync skips Clash. Create dedicated merge and rules profiles
in Clash Verge, then replace the example values with the corresponding UIDs
from the local `profiles.yaml` and your proxy group. The script checks UID,
type and filename, then takes over the two enhancement files. Existing bindings
to those files also receive the changed rules. By default the index is untouched.
Only remote UIDs explicitly listed in `CLASH_VERGE_REMOTE_UIDS` are rebound.
This optional operation rewrites the YAML index and may discard comments.
Close the editor before syncing. Never commit subscription data or backups.

Changed regular files are backed up under a private `dotfiles-backup-*` directory
beside `profiles.yaml`. To restore, disable the mapping, move the managed merge
link itself aside and restore each backed-up file to its original location.
The index lives beside the backup directory and enhancements belong in
`profiles/`. Restore the index only after checking for newer changes.

The tracked Clash rules currently support:

| Traffic | Route | Purpose |
| --- | --- | --- |
| `appstoreconnect.apple.com`, `api.appstoreconnect.apple.com`, `developer.apple.com` | `DIRECT` | Apple notarization/API access |
| `apple-cloudkit.com`, `aaplimg.com` | `DIRECT` | Notarization ticket and Apple CDN access |
| Apple notarization S3 acceleration and `us-west-2` endpoints | `DIRECT` | `notarytool` archive upload |
| `timestamp.apple.com` | Configured Apple proxy group | Code-signing TSA; domestic direct TLS was unreliable during verification |
| GitHub and `ssh.github.com` | Configured proxy group | TUN/fake-IP GitHub access |

After changing the tracked templates, run rebuild or
`scripts/sync-clash-verge.sh`, then reload the active Clash Verge profile.

## Legacy cleanup

Successful bootstrap and rebuild runs call cleanup automatically. To migrate an
additional existing machine independently, run:

```sh
~/.dotfiles/scripts/cleanup-legacy.sh
```

Standalone use prints the archival plan and asks for confirmation. It moves only
Agent links into `~/.local/state/dotfiles/platforms/`, a legacy-managed
`~/.local/bin/dot`, and the old state directory. It refuses an unrelated `dot`
entry and leaves ordinary files, directories, new Agent links, and unrelated
skills unchanged. Find the old state and links under the printed
`~/.dotfiles-legacy.XXXXXX` path, with home-relative names preserved.
