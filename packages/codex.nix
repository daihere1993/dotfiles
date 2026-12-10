{ fetchurl, stdenvNoCC }:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "codex";
  version = "0.175.0";

  src = fetchurl {
    url = "https://registry.npmjs.org/@openai/codex/-/codex-${finalAttrs.version}-darwin-arm64.tgz";
    hash = "sha512-+v4q0Nr+JAyyqrJGOcQGmJ64Tqcg7FK7bw2XnMNQQ6AGRxwaMUuXi4p9HUjfuC9C31ddnGrfVuiYftQq/QEQ1g==";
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
