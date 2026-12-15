#!/bin/bash
set -euo pipefail

repository=${DOTFILES_REPOSITORY:-$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)}
temporary=$(mktemp -d -t dotfiles-rebuild-test.XXXXXX)
trap 'rm -rf "$temporary"' EXIT
fixture="$temporary/repository"
fixture_home="$temporary/home"
mkdir -p "$fixture/scripts" "$fixture_home" "$temporary/bin"
ln -s "$fixture" "$fixture_home/.dotfiles"
touch "$fixture/.machine.nix"
cp "$repository/scripts/rebuild.sh" "$fixture/scripts/"
export PATH="$temporary/bin:$PATH"
export TRACE="$temporary/trace"

for step in init-local-secrets sync-clash-verge cleanup-legacy; do
  cat > "$fixture/scripts/$step.sh" <<SCRIPT
#!/bin/bash
echo "$step" >> "\$TRACE"
SCRIPT
  chmod +x "$fixture/scripts/$step.sh"
done
cat > "$fixture/scripts/update-codex.rb" <<'RUBY'
File.open(ENV.fetch("TRACE"), "a") { |file| file.puts("codex") }
exit Integer(ENV.fetch("CODEX_STATUS", "0"))
RUBY
cat > "$fixture/scripts/update-user-agents.sh" <<'SCRIPT'
echo "user-agents $2" >> "$TRACE"
exit 1
SCRIPT
cat > "$temporary/bin/darwin-rebuild" <<'SCRIPT'
#!/bin/bash
echo switch >> "$TRACE"
exit "${SWITCH_STATUS:-0}"
SCRIPT
chmod +x "$temporary/bin/darwin-rebuild"

# shellcheck disable=SC1091
source "$fixture/scripts/rebuild.sh"

discover_home() {
  # shellcheck disable=SC2034
  DISCOVERED_HOME=$fixture_home
}

sudo() {
  "$@"
}

expect_steps() {
  diff -u <(printf '%s\n' "$@") "$TRACE"
  : > "$TRACE"
}

main
expect_steps init-local-secrets codex switch 'user-agents false' sync-clash-verge cleanup-legacy

main --check
main --dry-run --skip-agent-updates
preview="$temporary/other checkout"
mkdir -p "$preview/home/config/wezterm"
touch "$preview/home/config/wezterm/wezterm.lua" "$preview/home/config/starship.toml"
main --repo "$preview" --dry-run
# The mock runs inside the preview subshell and sees its exported values.
# shellcheck disable=SC2031
wezterm() {
  [[ "$HOME" != "$fixture_home" && -f "$STARSHIP_CONFIG" && -f "$2" ]]
  printf '%s\n' "$HOME" > "$temporary/preview-location"
}
main --repo "$preview"
[[ ! -e "$(cat "$temporary/preview-location")" && ! -s "$TRACE" ]]
main --only clash
expect_steps sync-clash-verge
mkdir "$fixture_home/.dotfiles-rebuild.lock"
if main --skip-agent-updates 2>/dev/null; then
  exit 1
fi
rmdir "$fixture_home/.dotfiles-rebuild.lock"
[[ ! -s "$TRACE" ]]

export CODEX_STATUS=1
main
expect_steps init-local-secrets codex switch 'user-agents true' sync-clash-verge cleanup-legacy

main --skip-agent-updates
expect_steps init-local-secrets switch sync-clash-verge cleanup-legacy

export SWITCH_STATUS=1
set +e
( set -e; main )
status=$?
set -e
[[ "$status" == 1 ]]
expect_steps init-local-secrets codex switch
