{ fetchurl, stdenvNoCC }:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "codex";
  version = "0.177.4";

  src = fetchurl {
    url = "https://registry.npmjs.org/@openai/codex/-/codex-${finalAttrs.version}-darwin-arm64.tgz";
    hash = "sha512-3oTLmYi96o82dAFaxdxj0k1csY1Jw4if54aIrYUB1rE5UWNPv/mLzCQW9R4HjsVkuAOn4PUltYc41IJMDBh/9Q==";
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
