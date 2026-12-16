# API-key authentication must not depend on Cursor's saved-login keychain entry.
export AGENT_CLI_CREDENTIAL_STORE=file

() {
  [[ -n "${CURSOR_API_KEY-}" ]] && return 0

  local cursor_api_key
  cursor_api_key=$(/usr/bin/security find-generic-password \
    -a "$USER" -s nok-cursor-api-key -w 2>/dev/null) || return 0
  [[ -n "$cursor_api_key" ]] && export CURSOR_API_KEY="$cursor_api_key"
}

# Use Clash Verge only while its local mixed port is listening.
if /usr/bin/nc -z -G 1 127.0.0.1 7897 >/dev/null 2>&1; then
  [[ -n "$http_proxy" ]] || export http_proxy=http://127.0.0.1:7897
  [[ -n "$https_proxy" ]] || export https_proxy=http://127.0.0.1:7897
  [[ -n "$HTTPS_PROXY" ]] || export HTTPS_PROXY=http://127.0.0.1:7897
else
  # Remove stale Clash settings inherited from a parent shell.
  [[ ${http_proxy-} == http://127.0.0.1:7897 ]] && unset http_proxy
  [[ ${https_proxy-} == http://127.0.0.1:7897 ]] && unset https_proxy
  [[ ${HTTPS_PROXY-} == http://127.0.0.1:7897 ]] && unset HTTPS_PROXY
fi
