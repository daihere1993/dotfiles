#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
export HOME=$scratch
dest=$HOME/.config/dotfiles/wsl
backup=$HOME/.local/state/dotfiles/wsl/backups
mkdir -p "$dest"
echo custom > "$HOME/.zshrc"
if sh platforms/wsl/ready.sh; then exit 1; fi
echo legacy > "$dest/.zprofile.original"
bash platforms/wsl/backup.sh
[[ $(stat -c %a "$backup") == 700 && ! -e $dest/.zprofile.original ]]
[[ $(< "$backup/.zprofile.original") == legacy ]]
echo changed > "$HOME/.zshrc"
bash platforms/wsl/backup.sh
[[ $(< "$backup/.zshrc.original") == custom ]]
echo conflict > "$dest/.zprofile.original"
if bash platforms/wsl/backup.sh 2>"$scratch/error"; then exit 1; fi
grep -q 'backup conflict' "$scratch/error"
[[ $(< "$backup/.zprofile.original") == legacy && $(< "$dest/.zprofile.original") == conflict ]]
ln -sf "$PWD/platforms/wsl/space.inc" "$HOME/.zshrc"
sh platforms/wsl/ready.sh
CURSOR_API_KEY=dummy HERDR_WORKSPACE_ID=w1 HERDR_PANE_ID=w1:p1 DOTFILES_WORKDIR=/ zsh -fc '
  herdr() { echo tmp; }
  jq() { cat; }
  initial=$PWD
  source ./darwin-zsh.inc
  [[ $PWD == "$initial" ]]
'
echo 'Space shell checks passed'
