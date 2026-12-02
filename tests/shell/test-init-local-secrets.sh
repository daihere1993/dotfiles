#!/bin/bash
set -euo pipefail

repository=${DOTFILES_REPOSITORY:-$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)}
temporary=$(mktemp -d -t dotfiles-local-secrets-test.XXXXXX)
trap 'rm -rf "$temporary"' EXIT
checkout="$temporary/clean checkout"
mkdir "$checkout"

init="$repository/scripts/init-local-secrets.sh"
key="$checkout/.local/secrets/glm-api-key"
"$init" "$checkout"
[[ -f "$key" && ! -s "$key" ]]
[[ "$(/usr/bin/stat -f '%Lp' "$key")" == 600 ]]
[[ "$(/usr/bin/stat -f '%Lp' "$checkout/.local/secrets")" == 700 ]]

printf 'fixture-key\n' > "$key"
"$init" "$checkout"
[[ "$(<"$key")" == fixture-key ]]

mv "$key" "$temporary/original-key"
ln -s "$temporary/original-key" "$key"
if "$init" "$checkout" 2>/dev/null; then
  echo "symlink accepted as a local secret" >&2
  exit 1
fi
[[ "$(<"$temporary/original-key")" == fixture-key ]]

echo "local secret initialization tests passed"
