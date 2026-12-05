{ config, lib, ... }:
{
  # Cursor Agent and other user-installed tools keep stable launchers here.
  home.sessionPath = [ "$HOME/.local/bin" ];

  # Home Manager owns the shell startup files and replaces unmanaged versions.
  # Explicit targets avoid a leading "./" that breaks force-path matching.
  home.file."./.zshrc" = {
    force = true;
    target = ".zshrc";
  };
  home.file."./.zprofile" = {
    force = true;
    target = ".zprofile";
  };
  home.file."./.zshenv" = {
    force = true;
    target = ".zshenv";
  };

  programs.zsh = {
    enable = true;
    dotDir = config.home.homeDirectory;
    enableCompletion = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    oh-my-zsh.enable = false;

    history = {
      size = 50000;
      save = 50000;
      append = true;
      share = true;
      ignoreDups = true;
      ignoreAllDups = true;
      saveNoDups = true;
      findNoDups = true;
      ignoreSpace = true;
      expireDuplicatesFirst = true;
    };

    shellAliases = {
      ".." = "cd ..";
      add = "git add .";
      gb = "git branch";
      gs = "git status";
      gl = "git log --oneline --graph --decorate -20";
      push = "git push";
      pull = "git pull";
      cc = "claude --dangerously-skip-permissions";
      co = "codex --dangerously-bypass-approvals-and-sandbox";
      cow = "codex --dangerously-bypass-approvals-and-sandbox --worktree";
    };

    # Keep a managed login file even though no login-only initialization is needed.
    profileExtra = ''
      # Login shell initialization is managed by Home Manager.
    '';

    initContent = ''
      # API-key authentication must not depend on Cursor's saved-login keychain entry.
      export AGENT_CLI_CREDENTIAL_STORE=file

      () {
        [[ -n "''${CURSOR_API_KEY-}" ]] && return 0

        local cursor_api_key
        cursor_api_key=$(/usr/bin/security find-generic-password \
          -a "$USER" -s nok-cursor-api-key -w 2>/dev/null) || return 0
        [[ -n "$cursor_api_key" ]] && export CURSOR_API_KEY="$cursor_api_key"
      }

      # Use Clash Verge only while its local mixed port is listening.
      if /usr/bin/nc -z -G 1 127.0.0.1 7897 >/dev/null 2>&1; then
        export http_proxy=http://127.0.0.1:7897
        export https_proxy=http://127.0.0.1:7897
        export HTTPS_PROXY=http://127.0.0.1:7897
      else
        # Remove stale Clash settings inherited from a parent shell.
        [[ ''${http_proxy-} == http://127.0.0.1:7897 ]] && unset http_proxy
        [[ ''${https_proxy-} == http://127.0.0.1:7897 ]] && unset https_proxy
        [[ ''${HTTPS_PROXY-} == http://127.0.0.1:7897 ]] && unset HTTPS_PROXY
      fi

      # Machine-local shell overrides stay in an untracked file; see README.
      [[ -f "$HOME/.config/zsh/local.inc" ]] && source "$HOME/.config/zsh/local.inc"
    '';
  };

  programs.starship = {
    enable = true;
    enableZshIntegration = true;
    settings = {
      add_newline = false;
      format = "$directory$git_branch$git_status$git_metrics$cmd_duration$line_break$character";
      character = {
        success_symbol = "[❯](purple)";
        error_symbol = "[❯](red)";
      };
      cmd_duration.format = "[$duration]($style) ";
      git_branch.symbol = "";
      git_metrics.disabled = false;
    };
  };
}
