# shellcheck shell=bash
# Pane numbers survive server restarts. Runtime terminal IDs and labels do not.
_dotfiles_save_dir() {
  [[ $PWD != "$_df_last_dir" ]] || return 0
  local file
  for file in "$_df_pane" "$_df_tab"; do
    printf '%s\n' "$PWD" > "$file.$BASHPID" && mv -f -- "$file.$BASHPID" "$file" || return 0
  done
  _df_last_dir=$PWD
}

dotfiles_route_space() {
  local label mode=win root dir saved session
  label=$(/usr/bin/timeout 3s herdr.exe workspace get "$HERDR_WORKSPACE_ID" |
    jq -er --arg id "$HERDR_WORKSPACE_ID" '.result.workspace | select(.workspace_id == $id) | .label' | tr -d '\r')
  case $label in
    WSL|linux/*) mode=linux ;;
    PowerShell|ps/*) mode=ps ;;
    '') echo 'Herdr lookup failed; using Git Bash.' >&2; return ;;
  esac
  session=${HERDR_SESSION:-default}
  [[ $session =~ ^[a-zA-Z0-9_-]+$ && $HERDR_PANE_ID =~ ^w[0-9]+:p[0-9]+$ && $HERDR_TAB_ID =~ ^w[0-9]+:t[0-9]+$ ]] || return 0
  dir="$HOME/.local/state/dotfiles/herdr/$session/$mode"
  mkdir -p "$dir" || return
  _df_pane="$dir/${HERDR_PANE_ID/:/-}"
  _df_tab="$dir/${HERDR_TAB_ID/:/-}"
  if [[ $mode == linux ]]; then
    local probe
    if probe=$(< "$DOTFILES_ROOT/platforms/wsl/ready.sh") && [[ -n $probe ]] &&
      MSYS2_ARG_CONV_EXCL='*' wsl.exe -d Ubuntu-24.04 --exec /bin/sh -c "$probe"; then
      export MSYS2_ARG_CONV_EXCL='*'
      exec wsl.exe -d Ubuntu-24.04 --exec /bin/sh -c '
        export SHELL=/usr/bin/zsh DOTFILES_SPACE_PANE="$1" DOTFILES_SPACE_TAB="$2"
        exec "$SHELL" -il' sh "$session/${_df_pane##*/}" "$session/${_df_tab##*/}"
    fi
    echo 'Linux unavailable. Run rebuild --only wsl. Recovery shell: Windows Git Bash.' >&2
    return
  fi
  root=${DOTFILES_WORKDIR:-}
  if [[ -z $root && -r $HOME/.config/dotfiles/local.json ]]; then
    root=$(jq -r '.WorkDir // empty' "$HOME/.config/dotfiles/local.json" | tr -d '\r')
  fi
  root=$(cygpath -u "${root:-${DOTFILES_ROOT%/*}}") || return
  if [[ $mode == ps ]]; then
    export DF_PANE_PATH="$(cygpath -aw "$_df_pane")" DF_TAB_PATH="$(cygpath -aw "$_df_tab")" DF_PROJECTS="$(cygpath -aw "$root")"
    exec powershell.exe -NoLogo -NoExit -ExecutionPolicy RemoteSigned -File "$(cygpath -aw "$DOTFILES_ROOT/platforms/windows/space-prompt.ps1")"
  fi
  if [[ -f $_df_pane ]]; then IFS= read -r saved < "$_df_pane"
  elif [[ -f $_df_tab ]]; then IFS= read -r saved < "$_df_tab"; fi
  cd -- "${saved:-$root}" || cd -- "$root" || cd -- "$HOME" || return
  PROMPT_COMMAND+=('_dotfiles_save_dir')
}
