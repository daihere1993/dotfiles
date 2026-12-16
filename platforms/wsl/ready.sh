#!/bin/sh
# Both Windows callers pass this script to sh -c before entering Zsh.
test -x /usr/bin/zsh &&
  test -L ~/.zshrc &&
  grep -Fq DOTFILES_SPACE_PANE ~/.zshrc &&
  grep -Fq 'add-zsh-hook chpwd _dotfiles_save_dir' ~/.zshrc
