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
