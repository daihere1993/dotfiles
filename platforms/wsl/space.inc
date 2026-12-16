if [[ -n $DOTFILES_SPACE_PANE && -n $DOTFILES_SPACE_TAB ]]; then
  typeset -g _df_state=$HOME/.local/state/dotfiles/herdr
  typeset -g _df_pane=$_df_state/$DOTFILES_SPACE_PANE _df_tab=$_df_state/$DOTFILES_SPACE_TAB
  unset DOTFILES_SPACE_PANE DOTFILES_SPACE_TAB
  mkdir -p -- "${_df_pane:h}"
  () {
    local saved root=$HOME/dev_space/projects
    if [[ -f $_df_pane ]]; then IFS= read -r saved < "$_df_pane"
    elif [[ -f $_df_tab ]]; then IFS= read -r saved < "$_df_tab"; fi
    cd -- "${saved:-$root}" || cd -- "$root" || cd -- "$HOME"
  }
  _dotfiles_save_dir() {
    local file
    for file in "$_df_pane" "$_df_tab"; do
      print -r -- "$PWD" > "$file.$$" && mv -f -- "$file.$$" "$file"
    done
  }
  autoload -Uz add-zsh-hook
  add-zsh-hook chpwd _dotfiles_save_dir
  _dotfiles_save_dir
fi
