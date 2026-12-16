{ config, homeDirectory, lib, pkgs, username, ... }:
let
  # Mutable editor configuration stays in the checkout instead of the Nix store.
  repositoryRoot = "${homeDirectory}/.dotfiles";

  # Discover only well-formed direct child skill directories for deployment.
  skillsDirectory = ./ai-agent/skills;
  skillEntries = builtins.readDir skillsDirectory;
  allSkillIds = builtins.attrNames skillEntries;
  isValidSkillId = skillId:
    builtins.match "^93g-[a-z0-9]+(-[a-z0-9]+)*$" skillId != null;
  hasSkillFile = skillId:
    builtins.pathExists (skillsDirectory + "/${skillId}/SKILL.md");
  skillIds = builtins.filter
    (skillId:
      skillEntries.${skillId} == "directory"
      && isValidSkillId skillId
      && hasSkillFile skillId)
    allSkillIds;
  invalidSkillKinds = builtins.filter
    (skillId: skillEntries.${skillId} != "directory")
    allSkillIds;
  invalidSkillIds = builtins.filter
    (skillId: !isValidSkillId skillId)
    allSkillIds;
  missingSkillFiles = builtins.filter
    (skillId: skillEntries.${skillId} == "directory" && !hasSkillFile skillId)
    allSkillIds;

  skillRoots = [
    ".agents/skills"
    ".claude/skills"
    ".cursor/skills"
    ".zcode/skills"
  ];
  mkOutOfStoreFile = sourcePath: {
    source = config.lib.file.mkOutOfStoreSymlink "${repositoryRoot}/${sourcePath}";
    force = true;
  };
  agentRuleFiles = {
    ".codex/AGENTS.md" = mkOutOfStoreFile "ai-agent/AGENTS.md";
    ".claude/CLAUDE.md" = mkOutOfStoreFile "ai-agent/AGENTS.md";
    ".pi/agent/AGENTS.md" = mkOutOfStoreFile "ai-agent/AGENTS.md";
    ".zcode/AGENTS.md" = mkOutOfStoreFile "ai-agent/AGENTS.md";
  };
  agentSkillFiles = lib.listToAttrs (lib.concatMap
    (skillId: map
      (root: {
        name = "${root}/${skillId}";
        value = mkOutOfStoreFile "ai-agent/skills/${skillId}";
      })
      skillRoots)
    skillIds);

  # Mermaid renderer for Neovim markdown preview.
  bm = pkgs.callPackage ./packages/bm.nix { };
  manifest = builtins.fromJSON (builtins.readFile ./shared/packages.json);
  resolveTool = item:
    lib.attrByPath (lib.splitString "." item.mac)
      (throw "Unknown Nix package in shared/packages.json: ${item.mac}")
      pkgs;
  nixTools = map resolveTool (builtins.filter (item: item.nix or false) manifest);

  # Keep the tracked scripts authoritative while exposing short launch commands.
  mkDotfilesCommand = name:
    pkgs.writeShellScriptBin name ''
      if ! repository=$(CDPATH= cd -P -- "${repositoryRoot}" && pwd -P); then
        printf '%s\n' "${name} requires a valid dotfiles checkout" >&2
        exit 1
      fi
      exec "$repository/scripts/${name}.sh" "$@"
    '';
  dotfilesCommands = map mkDotfilesCommand [
    "bootstrap"
    "rebuild"
  ];
in
{
  imports = [
    ./codex.nix
    ./zsh.nix
  ];

  # Define the Home Manager account and keep its own CLI available.
  home = {
    inherit username homeDirectory;
    stateVersion = "26.05";

    # Shared development tools plus Neovim's direct command-line dependencies.
    packages = nixTools ++ [
      (pkgs.python3.withPackages (ps: [ ps.pyyaml ]))
      bm
    ] ++ dotfilesCommands;
  };
  fonts.fontconfig.enable = true;
  home.sessionVariables.EDITOR = "nvim";

  programs.home-manager.enable = true;

  # Keep the portable Git configuration here; machine-local overrides stay untracked.
  programs.git = {
    enable = true;
    includes = [
      { path = "${repositoryRoot}/home/config/git.inc"; }
      { path = "~/.config/git/local.inc"; }
    ];
  };

  # Terminal Git UI; installs the binary and manages ~/.config/lazygit/config.yml.
  programs.lazygit = {
    enable = true;
    settings = {
      gui.nerdFontsVersion = "3"; # Reuse the already-installed nerd-fonts.hack.
    };
  };

  # Provide safe shared SSH defaults while allowing private hosts in an untracked file.
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    includes = [ "~/.ssh/config.local" ];
    settings = {
      "*" = {
        AddKeysToAgent = "yes";
        Compression = true;
        ControlMaster = "auto";
        ControlPersist = "10m";
        ServerAliveInterval = 60;
        ServerAliveCountMax = 3;
      };
      "github.com" = {
        HostName = "ssh.github.com";
        Port = 443;
        User = "git";
        IdentityFile = "~/.ssh/id_rsa";
      };
    };
  };

  # Neovim 0.12 supplies vim.pack, which the tracked Lua configuration requires.
  assertions = [
    {
      assertion = lib.all lib.isDerivation nixTools;
      message = "Every nix entry in shared/packages.json must resolve to a package";
    }
    {
      assertion = lib.versionAtLeast pkgs.neovim-unwrapped.version "0.12";
      message = "Neovim 0.12 or newer is required by the vim.pack configuration";
    }
    {
      assertion = invalidSkillKinds == [ ];
      message = "Agent skill entries must be directories: ${lib.concatStringsSep ", " invalidSkillKinds}";
    }
    {
      assertion = invalidSkillIds == [ ];
      message = "Agent skill IDs must use 93g- followed by lowercase alphanumeric words separated by hyphens: ${lib.concatStringsSep ", " invalidSkillIds}";
    }
    {
      assertion = missingSkillFiles == [ ];
      message = "Agent skill directories must contain SKILL.md: ${lib.concatStringsSep ", " missingSkillFiles}";
    }
  ];

  programs.neovim = {
    enable = true;
    package = pkgs.neovim-unwrapped;
    sideloadInitLua = true;
  };

  # Use out-of-store links so tracked edits take effect without rebuilding.
  home.file = agentRuleFiles // agentSkillFiles // {
    ".config/nvim".source =
      config.lib.file.mkOutOfStoreSymlink "${repositoryRoot}/home/config/nvim";
    ".config/herdr/config.toml".source =
      config.lib.file.mkOutOfStoreSymlink "${repositoryRoot}/home/config/herdr/config.toml";
    ".config/wezterm".source =
      config.lib.file.mkOutOfStoreSymlink "${repositoryRoot}/home/config/wezterm";
  };
}
