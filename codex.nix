{ homeDirectory, lib, pkgs, ... }:
let
  codex = pkgs.callPackage ./packages/codex.nix { };
  glmKeyFile = "${homeDirectory}/.dotfiles/.local/secrets/glm-api-key";
  glm = pkgs.writeShellScriptBin "codex-glm" ''
    key_file=${lib.escapeShellArg glmKeyFile}
    if [[ ! -f "$key_file" || ! -r "$key_file" || ! -s "$key_file" ]]; then
      printf 'Put your GLM API key in %s and set its permissions to 0600.\n' "$key_file" >&2
      exit 1
    fi
    exec ${lib.getExe codex} --profile glm "$@"
  '';
  toml = pkgs.formats.toml { };
in
{
  home.packages = [ codex glm ];
  home.file.".codex/glm-models.json".source = ./home/config/codex/glm-models.json;
  home.file.".codex/glm.config.toml".source = toml.generate "codex-glm-profile" {
    model = "glm-5.3-flash";
    model_provider = "ZAI";
    model_reasoning_effort = "max";
    model_catalog_json = "${homeDirectory}/.codex/glm-models.json";
    model_providers.ZAI = {
      name = "ZAI";
      base_url = "https://open.bigmodel.cn/api/v1";
      wire_api = "responses";
      auth = {
        command = "/bin/cat";
        args = [ glmKeyFile ];
      };
    };
  };

  programs.zsh.shellAliases = {
    cog = "${lib.getExe glm} --dangerously-bypass-approvals-and-sandbox";
    cogw = "${lib.getExe glm} --dangerously-bypass-approvals-and-sandbox --worktree";
  };
}
