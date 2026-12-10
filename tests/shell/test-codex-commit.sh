#!/bin/bash
set -euo pipefail

repository=${DOTFILES_REPOSITORY:-$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)}
temporary=$(mktemp -d -t dotfiles-codex-commit-test.XXXXXX)
trap 'rm -rf "$temporary"' EXIT

fixture="$temporary/repository"
mkdir -p "$fixture/packages"
git -C "$fixture" init -q
git -C "$fixture" config user.email codex-test@example.com
git -C "$fixture" config user.name "Codex Test"

cat > "$fixture/packages/codex.nix" <<'NIX'
{ fetchurl, lib, stdenvNoCC }:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "codex";
  version = "0.174.0";
})
NIX
git -C "$fixture" add packages/codex.nix
git -C "$fixture" -c commit.gpgsign=false commit -qm "chore(codex): bump CLI to 0.174.0"

ruby="$repository/scripts/update-codex.rb"

sed -i.bak 's/0\.174\.0/0.175.0/' "$fixture/packages/codex.nix"
rm "$fixture/packages/codex.nix.bak"
/usr/bin/ruby "$ruby" --commit-only "$fixture" 0.175.0

[[ $(git -C "$fixture" log -1 --format=%s) == "chore(codex): bump CLI to 0.175.0" ]]
[[ -z $(git -C "$fixture" status --porcelain) ]]

output=$(/usr/bin/ruby "$ruby" --commit-only "$fixture" 0.175.0 2>&1)
[[ $output == *"nothing to commit"* ]]

plain="$temporary/plain"
mkdir -p "$plain"
output=$(/usr/bin/ruby "$ruby" --commit-only "$plain" 0.175.0 2>&1)
[[ $output == *"not a git repository"* ]]

echo "test-codex-commit: ok"
