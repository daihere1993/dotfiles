#!/bin/bash
set -euo pipefail

die() {
  echo "$*" >&2
  exit 1
}

discover_home() {
  local uid username record home_directory
  uid=$(/usr/bin/id -u)
  [[ "$uid" != 0 ]] || die "rebuild must run as the login user, not root"
  username=$(/usr/bin/id -un)
  record=$(/usr/bin/dscl . -read "/Users/$username" NFSHomeDirectory) \
    || die "could not read the Home directory for $username"
  home_directory=${record#NFSHomeDirectory: }
  [[ "$home_directory" == /* && "$home_directory" != *$'\n'* ]] \
    || die "Directory Services returned an invalid Home directory: $home_directory"
  DISCOVERED_HOME=$home_directory
}

canonical_directory() {
  local directory=$1
  (CDPATH='' cd -P -- "$directory" && pwd -P)
}

verify_dotfiles_link() {
  local home_directory=$1 repository=$2 link resolved_link
  link="$home_directory/.dotfiles"
  [[ -L "$link" && -e "$link" ]] \
    || die ".dotfiles must be a valid symlink; run scripts/bootstrap.sh"
  resolved_link=$(canonical_directory "$link") \
    || die ".dotfiles does not resolve to a directory: $link"
  [[ "$resolved_link" == "$repository" ]] \
    || die ".dotfiles does not point to this repository: $link"
}

preview_repo() (
  local root=$1 sandbox
  [[ -f "$root/home/config/wezterm/wezterm.lua" && -f "$root/home/config/starship.toml" ]] \
    || die "missing terminal configuration in $root"
  sandbox=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-preview.XXXXXX")
  trap 'rm -rf -- "$sandbox"' EXIT
  mkdir -p "$sandbox/.config"
  cp -R "$root/home/config/wezterm" "$sandbox/.config/"
  cp "$root/home/config/starship.toml" "$sandbox/.config/"
  export HOME="$sandbox" XDG_CONFIG_HOME="$sandbox/.config"
  export XDG_CACHE_HOME="$sandbox/.cache" XDG_DATA_HOME="$sandbox/.local/share"
  export STARSHIP_CONFIG="$XDG_CONFIG_HOME/starship.toml" ZDOTDIR="$sandbox"
  printf '%s\n' "eval \"\$(starship init zsh)\"" > "$sandbox/.zshrc"
  echo "Previewing trusted terminal configuration only. System modules skipped."
  wezterm --config-file "$XDG_CONFIG_HOME/wezterm/wezterm.lua" start --always-new-process --cwd "$sandbox" -- /bin/zsh -i
)

main() (
  local script_directory repository machine_file darwin_rebuild
  local update_agents=true codex_failed=false

  local mode=apply module=all alternate='' lock
  local usage='Usage: rebuild [--skip-agent-updates] [--check|--dry-run] [--only agents|clash|wezterm] [--repo PATH]'
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --skip-agent-updates) update_agents=false ;;
      --check|--dry-run) mode=$1 ;;
      --only) module=${2:?missing module}; shift ;;
      --repo) alternate=$(canonical_directory "${2:?missing repository}") || die "$usage"; shift ;;
      --help|-h) echo "$usage"; return 0 ;;
      *) die "$usage" ;;
    esac
    shift
  done
  case "$module" in
    all|clash|agents|wezterm) ;;
    *) die "$usage" ;;
  esac
  if [[ -n "$alternate" ]]; then
    [[ "$module" == all || "$module" == wezterm ]] || die "only terminal previews are supported"
    if [[ "$mode" != apply ]]; then
      [[ -f "$alternate/home/config/wezterm/wezterm.lua" && -f "$alternate/home/config/starship.toml" ]] || die "missing preview files"
      echo "Would preview WezTerm and Starship from $alternate"
    else
      preview_repo "$alternate"
    fi
    return
  fi

  script_directory=$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
  repository=$(canonical_directory "$script_directory/..")
  discover_home
  verify_dotfiles_link "$DISCOVERED_HOME" "$repository"

  machine_file="$repository/.machine.nix"
  [[ -f "$machine_file" && ! -L "$machine_file" ]] \
    || die "missing machine identity: $machine_file; run scripts/bootstrap.sh"
  darwin_rebuild=$(command -v darwin-rebuild || true)
  [[ -n "$darwin_rebuild" && -x "$darwin_rebuild" ]] \
    || die "darwin-rebuild is unavailable; run scripts/bootstrap.sh"

  if [[ "$mode" != apply ]]; then
    echo "Verified registration, identity file and darwin-rebuild: $repository"
    echo "Selected module: $module; agent updates enabled: $update_agents"
    echo "Full rebuild would initialize secrets, switch macOS generation, sync Clash and clean legacy links."
    echo "Nix evaluation and downloads skipped for read-only checks."
    return 0
  fi
  if [[ "$module" == wezterm ]]; then
    [[ "$DISCOVERED_HOME/.config/wezterm" -ef "$repository/home/config/wezterm" ]] || die "run a full rebuild to restore the WezTerm link"
    echo "WezTerm already reads the checkout directly."
    return 0
  fi
  lock="$DISCOVERED_HOME/.dotfiles-rebuild.lock"
  mkdir "$lock" || die "check for active rebuild before removing stale lock $lock"
  trap 'rmdir "$lock"' EXIT
  if [[ "$module" == clash ]]; then
    "$repository/scripts/sync-clash-verge.sh"
    return
  fi
  if [[ "$module" == agents ]]; then
    "$update_agents" || die "agent updates disabled"
    echo "Updating user agents only. Nix-managed agents require a full switch."
    bash "$repository/scripts/update-user-agents.sh" "$DISCOVERED_HOME" false
    return
  fi
  "$repository/scripts/init-local-secrets.sh"
  if "$update_agents"; then
    /usr/bin/ruby "$repository/scripts/update-codex.rb" "$repository" || codex_failed=true
  fi
  sudo /usr/bin/env DOTFILES_MACHINE="$machine_file" "$darwin_rebuild" \
    switch --impure --flake "$DISCOVERED_HOME/.dotfiles#mac"
  if "$update_agents"; then
    bash "$repository/scripts/update-user-agents.sh" "$DISCOVERED_HOME" "$codex_failed" || true
  fi
  "$repository/scripts/sync-clash-verge.sh"
  "$repository/scripts/cleanup-legacy.sh" --yes
)

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
