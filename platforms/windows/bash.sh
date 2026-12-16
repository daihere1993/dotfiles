# shellcheck shell=bash
[[ $- == *i* && -z $DOTFILES_SHELL_READY ]] || return 0
DOTFILES_SHELL_READY=1
_df_start_herdr=${DOTFILES_START_HERDR:-}
unset DOTFILES_START_HERDR
if [[ -n $HERDR_WORKSPACE_ID && -z $DOTFILES_ISOLATED && $DOTFILES_ROUTED_PANE != "$HERDR_SOCKET_PATH:$HERDR_PANE_ID" && $DOTFILES_SPACE_ROUTING != 0 ]]; then
  export DOTFILES_ROUTED_PANE="$HERDR_SOCKET_PATH:$HERDR_PANE_ID"
  # shellcheck disable=SC1091
  source "$DOTFILES_ROOT/platforms/windows/space.sh"
  dotfiles_route_space
fi
export EDITOR=nvim
export LANG="${LANG:-en_US.UTF-8}"
export STARSHIP_CONFIG="$DOTFILES_ROOT/home/config/starship.toml"
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:$PATH" ;;
esac
source "$DOTFILES_ROOT/home/config/aliases.sh"
_dotfiles_run() {
  if [[ -n $DOTFILES_ISOLATED ]]; then
    echo 'Leave preview before running lifecycle commands.' >&2
    return 1
  fi
  local argv=() arg
  while (($#)); do
    arg=$1
    shift
    argv+=("$arg")
    if [[ $arg == --repo && $# -gt 0 ]]; then
      arg=$(cygpath -aw "$1") || return 1
      argv+=("$arg")
      shift
    fi
  done
  MSYS2_ARG_CONV_EXCL='*' powershell.exe -NoProfile -ExecutionPolicy RemoteSigned \
    -File "$(cygpath -w "$DOTFILES_ROOT/platforms/windows/main.ps1")" "${argv[@]}"
}
bootstrap() { _dotfiles_run bootstrap "$@"; }
rebuild() { _dotfiles_run rebuild "$@"; }
doctor() { _dotfiles_run doctor "$@"; }
herdr() {
  if (( $# == 0 )) && [[ -z $HERDR_PANE_ID && $DOTFILES_SPACE_ROUTING != 0 ]]; then
    powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "$(cygpath -aw "$DOTFILES_ROOT/platforms/windows/spaces.ps1")" || return
  fi
  herdr.exe "$@"
}
codex-glm() {
  [[ -s "$HOME/.config/dotfiles/glm-api-key" ]] || { echo 'Missing local GLM key' >&2; return 1; }
  codex --profile glm "$@"
}
alias cog='codex-glm --dangerously-bypass-approvals-and-sandbox'
alias cogw='codex-glm --dangerously-bypass-approvals-and-sandbox --worktree'
# Refresh only values previously set by this function.
dotfiles-proxy() {
  local port=$DOTFILES_PROXY_PORT key value
  local dir="$APPDATA/io.github.clash-verge-rev.clash-verge-rev"
  if [[ -z $port && -r "$dir/config.yaml" ]]; then
    while read -r key value _; do
      if [[ $key == mixed-port: ]]; then port=${value%$'\r'}; break; fi
    done < "$dir/config.yaml"
  fi
  if [[ -n $_df_proxy ]]; then
    for key in http_proxy https_proxy HTTPS_PROXY; do
      [[ ${!key} == "$_df_proxy" ]] && unset "$key"
    done
  fi
  _df_proxy=
  [[ $port =~ ^[0-9]{1,5}$ && $port -gt 0 && $port -lt 65536 ]] || return 0
  [[ -z $http_proxy$HTTP_PROXY$https_proxy$HTTPS_PROXY$ALL_PROXY$all_proxy ]] || return 0
  if (: >/dev/tcp/127.0.0.1/"$port") 2>/dev/null; then
    _df_proxy="http://127.0.0.1:$port"
    # Windows compares environment names case-insensitively. Exporting both
    # spellings of https_proxy breaks Neovim's provider job environment.
    export http_proxy="$_df_proxy" https_proxy="$_df_proxy"
  fi
}
dotfiles-proxy
shopt -s histappend
HISTSIZE=10000
HISTFILESIZE=20000
PROMPT_COMMAND+=('history -a')
if [[ $TERM_PROGRAM == WezTerm && -n $LOCALAPPDATA ]]; then
  _df_ble="$(cygpath -u "$LOCALAPPDATA")/Programs/dotfiles-blesh/ble.sh"
  if [[ -r $_df_ble ]]; then
    export USER="${USER:-$USERNAME}"
    # shellcheck disable=SC1090
    source "$_df_ble"
    bleopt complete_auto_complete=1
    bleopt complete_auto_complete_opts=syntax-disabled
  fi
  unset _df_ble
fi
# shellcheck disable=SC1091
[[ ! -f "$HOME/.config/dotfiles/local.sh" ]] || source "$HOME/.config/dotfiles/local.sh"
if command -v starship >/dev/null; then eval "$(starship init bash)"; fi

# Run in the interactive shell so detach and startup failures leave a prompt.
if [[ $_df_start_herdr == 1 && -z $DOTFILES_ISOLATED && -z $HERDR_PANE_ID && -z $HERDR_WORKSPACE_ID ]] &&
   command -v herdr.exe >/dev/null; then
  herdr || :
fi
unset _df_start_herdr
