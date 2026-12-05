{ fetchurl, stdenvNoCC }:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "codex";
  version = "0.174.0";

  src = fetchurl {
    url = "https://registry.npmjs.org/@openai/codex/-/codex-${finalAttrs.version}-darwin-arm64.tgz";
    hash = "sha512-ie0JZzv1LN9jfbD8qNHYFSFNKdcaupfzHyxlXEyIpmyImAOq3Hf5Gj0FvQybgPIj7whAbypDM7Ym8ykf2AVANA==";
  };

  dontStrip = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin" "$out/libexec/codex"
    cp -R vendor/aarch64-apple-darwin/. "$out/libexec/codex/"
    ln -s "$out/libexec/codex/bin/codex" "$out/bin/codex"
    ln -s "$out/libexec/codex/bin/codex-code-mode-host" "$out/bin/codex-code-mode-host"
    runHook postInstall
  '';

  meta = {
    homepage = "https://github.com/openai/codex";
    mainProgram = "codex";
    platforms = [ "aarch64-darwin" ];
  };
})
