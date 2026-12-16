{ config, lib, pkgs, ... }:
{
  # Cursor Agent and other user-installed tools keep stable launchers here.
  programs.zsh.envExtra = lib.mkIf pkgs.stdenv.isLinux ''
    [[ ! -r "$HOME/.nix-profile/etc/profile.d/nix.sh" ]] || source "$HOME/.nix-profile/etc/profile.d/nix.sh"
    export PATH="$HOME/.nix-profile/bin:$PATH"
  '';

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

    # Keep a managed login file even though no login-only initialization is needed.
    profileExtra = ''
      # Login shell initialization is managed by Home Manager.
    '';

    initContent = ''
      ${builtins.readFile ./home/config/aliases.sh}

      ${lib.optionalString pkgs.stdenv.isDarwin (builtins.readFile ./darwin-zsh.inc)}
      ${lib.optionalString pkgs.stdenv.isLinux (builtins.readFile ./platforms/wsl/space.inc)}

      # Machine-local shell overrides stay in an untracked file; see README.
      [[ -f "$HOME/.config/zsh/local.inc" ]] && source "$HOME/.config/zsh/local.inc"
    '';
  };

  programs.starship = {
    enable = true;
    enableZshIntegration = true;
    settings = builtins.fromTOML (builtins.readFile ./home/config/starship.toml);
  };
}
