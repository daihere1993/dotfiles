#!/bin/bash
set -euo pipefail

die() {
  echo "$*" >&2
  exit 1
}

canonical_directory() {
  local directory=$1
  (CDPATH='' cd -P -- "$directory" && pwd -P)
}

discover_home() {
  local uid username record home_directory
  uid=$(/usr/bin/id -u)
  [[ "$uid" != 0 ]] || die "sync-clash-verge must run as the login user, not root"
  username=$(/usr/bin/id -un)
  record=$(/usr/bin/dscl . -read "/Users/$username" NFSHomeDirectory) \
    || die "could not read the Home directory for $username"
  home_directory=${record#NFSHomeDirectory: }
  [[ "$home_directory" == /* && "$home_directory" != *$'\n'* ]] \
    || die "Directory Services returned an invalid Home directory: $home_directory"
  DISCOVERED_HOME=$home_directory
}

load_local_config() {
  local local_inc=$1
  CLASH_VERGE_MERGE_UID=${CLASH_VERGE_MERGE_UID:-}
  CLASH_VERGE_RULES_UID=${CLASH_VERGE_RULES_UID:-}
  CLASH_VERGE_PROXY_GROUP=${CLASH_VERGE_PROXY_GROUP:-}
  CLASH_VERGE_REMOTE_UIDS=${CLASH_VERGE_REMOTE_UIDS:-}

  if [[ -f "$local_inc" ]]; then
    # shellcheck disable=SC1090
    source "$local_inc"
  fi
}

sync_clash_verge() {
  local repository=$1
  local home_directory=$2
  local profiles_directory=${CLASH_VERGE_PROFILES_DIR:-"$home_directory/Library/Application Support/io.github.clash-verge-rev.clash-verge-rev/profiles"}
  local local_inc="$home_directory/.config/clash-verge/local.inc"
  local merge_source="$repository/home/config/clash-verge/github-merge.yaml"
  local rules_template="$repository/home/config/clash-verge/github-rules.yaml.in"
  local profiles_config

  [[ -d "$profiles_directory" ]] || {
    echo "Clash Verge profiles directory not found; skipping clash-verge sync."
    return 0
  }
  [[ -f "$merge_source" ]] || die "missing tracked merge config: $merge_source"
  [[ -f "$rules_template" ]] || die "missing tracked rules template: $rules_template"

  load_local_config "$local_inc"

  if [[ -z "$CLASH_VERGE_MERGE_UID$CLASH_VERGE_RULES_UID$CLASH_VERGE_PROXY_GROUP$CLASH_VERGE_REMOTE_UIDS" ]]; then
    echo "No local Clash Verge mapping; skipping sync."
    return 0
  fi
  profiles_config="$(dirname "$profiles_directory")/profiles.yaml"
  /usr/bin/ruby "$repository/scripts/bind-clash-verge-profiles.rb" \
    "$profiles_config" "$CLASH_VERGE_MERGE_UID" "$CLASH_VERGE_RULES_UID" \
    "$CLASH_VERGE_REMOTE_UIDS" "$CLASH_VERGE_PROXY_GROUP" \
    "$merge_source" "$rules_template" "$profiles_directory" || die "Clash Verge sync failed"
  echo "Reload the active Clash Verge profile if it is already running."
}

main() {
  local script_directory repository

  script_directory=$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
  repository=${DOTFILES_REPOSITORY:-$(canonical_directory "$script_directory/..")}
  discover_home
  sync_clash_verge "$repository" "$DISCOVERED_HOME"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
