#!/usr/bin/env bash
set -euo pipefail
dest=$HOME/.config/dotfiles/wsl
# Keep private startup files outside the source tree copied to the Nix store.
backup=$HOME/.local/state/dotfiles/wsl/backups
install -d -m 700 "$backup"
for file in .zshrc .zprofile .zshenv; do
  original=$backup/$file.original
  legacy=$dest/$file.original
  if [[ -e $legacy || -L $legacy ]]; then
    if [[ ! -f $legacy || -L $legacy || -e $original || -L $original ]]; then
      echo "Resolve backup conflict before building: $legacy and $original" >&2
      exit 1
    fi
    mv -- "$legacy" "$original"
  elif [[ -f $HOME/$file && ! -L $HOME/$file && ! -e $original && ! -L $original ]]; then
    install -m 600 "$HOME/$file" "$original"
  fi
done
