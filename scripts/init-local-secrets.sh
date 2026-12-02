#!/bin/bash
set -euo pipefail

script_directory=$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
repository=$(CDPATH='' cd -P -- "$script_directory/.." && pwd -P)
# An explicit checkout lets the filesystem tests use a fresh local directory.
repository=${1:-$repository}
umask 077

for directory in "$repository/.local" "$repository/.local/secrets"; do
  if [[ -L "$directory" ]]; then
    printf 'Expected a local directory at %s\n' "$directory" >&2
    exit 1
  fi
  mkdir -p -- "$directory"
done

key_file="$repository/.local/secrets/glm-api-key"
if [[ -L "$key_file" || ( -e "$key_file" && ! -f "$key_file" ) ]]; then
  printf 'Expected a regular file at %s\n' "$key_file" >&2
  exit 1
fi

if [[ ! -f "$key_file" ]]; then
  (set -o noclobber; : > "$key_file")
  printf 'Created %s. Add your GLM API key on a single line.\n' "$key_file"
fi
