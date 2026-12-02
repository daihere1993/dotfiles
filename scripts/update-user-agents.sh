#!/bin/bash
set -euo pipefail

update_pi() {
  local prefix=/opt/homebrew package=@earendil-works/pi-coding-agent latest current manifest
  manifest="$prefix/lib/node_modules/$package/package.json"
  [[ -f "$manifest" && -x "$prefix/bin/pi" ]] || return 0
  current=$(/usr/bin/ruby -rjson -e 'puts JSON.parse(File.read(ARGV.fetch(0))).fetch("version")' "$manifest") \
    || return 1
  latest=$(npm view "$package@latest" version --fetch-retries=0 --fetch-timeout=20000) || return 1
  [[ "$latest" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
  if [[ "$current" == "$latest" ]]; then
    echo "Pi: up to date ($current)"
    return 0
  fi
  npm install --global --prefix "$prefix" --ignore-scripts --no-audit --no-fund \
    --fetch-retries=0 --fetch-timeout=20000 "$package@$latest"
}

main() {
  local home_directory=$1 codex_failed=$2 failed=()
  if "$codex_failed"; then
    failed+=("Codex")
  fi
  if [[ -x "$home_directory/.local/bin/claude" ]]; then
    HOME="$home_directory" "$home_directory/.local/bin/claude" update || failed+=("Claude Code")
  fi
  if [[ -x "$home_directory/.local/bin/agent" ]]; then
    HOME="$home_directory" "$home_directory/.local/bin/agent" update || failed+=("Cursor CLI")
  fi
  update_pi || failed+=("Pi")
  if [[ -n "${failed[*]:-}" ]]; then
    printf 'Agent updates failed:\n' >&2
    printf '  - %s\n' "${failed[@]}" >&2
    return 1
  fi
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
