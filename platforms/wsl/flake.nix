{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    home-manager.url = "github:nix-community/home-manager/release-26.05";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { nixpkgs, home-manager, ... }:
    let
      username = builtins.getEnv "USER";
      pkgs = import nixpkgs { system = "x86_64-linux"; };
    in
    {
      homeConfigurations.wsl = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules = [
          ./zsh.nix
          {
            home = {
              inherit username;
              homeDirectory = builtins.getEnv "HOME";
              stateVersion = "26.05";
              packages = [ pkgs.git pkgs.jq pkgs.neovim pkgs.nodejs pkgs.pnpm ];
            };
            programs.home-manager.enable = true;
          }
        ];
      };
    };
}
