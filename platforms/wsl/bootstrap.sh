#!/usr/bin/env bash
set -euo pipefail
[[ $EUID != 0 && $(uname -m) == x86_64 ]] || { echo 'Use a regular x86_64 Ubuntu user.' >&2; exit 1; }
root=$(cd "$(dirname "$0")/../.." && pwd)
dest=$HOME/.config/dotfiles/wsl
mkdir -p "$HOME/dev_space/projects" "$dest/home/config"
mkdir -p "$dest/platforms/wsl"
install -m 644 "$root/platforms/wsl/space.inc" "$dest/platforms/wsl/"
if ! command -v zsh >/dev/null || ! command -v curl >/dev/null; then
  sudo apt-get update
  sudo apt-get install -y curl zsh
fi
if [[ ! -e $HOME/.nix-profile/etc/profile.d/nix.sh ]] && ! command -v nix >/dev/null; then
  installer=$(mktemp)
  trap 'rm -f "$installer"' EXIT
  curl -fsSL https://nixos.org/nix/install -o "$installer"
  sh "$installer" --no-daemon
fi
# shellcheck disable=SC1091
if [[ -r $HOME/.nix-profile/etc/profile.d/nix.sh ]]; then . "$HOME/.nix-profile/etc/profile.d/nix.sh"; fi
export NIX_CONFIG="experimental-features = nix-command flakes"
install -m 644 "$root/platforms/wsl/flake.nix" "$root/zsh.nix" "$dest/"
install -m 644 "$root/home/config/"{aliases.sh,starship.toml} "$dest/home/config/"
cd "$dest"
bash "$root/platforms/wsl/backup.sh"
nix build --impure --no-link --print-out-paths .#homeConfigurations.wsl.activationPackage > activation-path
"$(cat activation-path)/activate"
/usr/bin/zsh -ilc 'command -v starship && command -v git'
