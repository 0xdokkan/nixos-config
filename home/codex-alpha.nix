# ══ Codex CLI from the alpha channel ══════════════════════════════════
# The official package of the prerelease on GitHub, prebuilt, instead of
# the from-source build of llm-agents (which follows only the stable
# releases, and an alpha from source would be a full Rust compilation at
# every update, with no cache). Version, URL and hash are in
# codex-alpha.json: `nixup` (all and ai) updates them with
# codex-alpha-update.sh, to the release published last, be it alpha or
# stable.
#
# The package is the one upstream installs (bin/, codex-path/rg,
# codex-resources/bwrap and the voice component), so codex finds
# everything by itself. Compared with llm-agents, its Nix patches are
# missing: the app-server daemon, if you use it, installs and updates
# itself in ~/.codex.
{ pkgs }:

let
  inherit (pkgs) lib;
  pin = lib.importJSON ./codex-alpha.json;
in
pkgs.stdenv.mkDerivation {
  pname = "codex";
  inherit (pin) version;

  src = pkgs.fetchurl { inherit (pin) url hash; };
  # The tar has several top-level folders (bin, codex-path, codex-resources).
  sourceRoot = ".";

  nativeBuildInputs = [ pkgs.installShellFiles ];
  dontConfigure = true;
  dontBuild = true;
  # The binaries stay as upstream publishes them: strip and shrink-rpath
  # would touch the $ORIGIN the voice component finds its libraries with.
  dontStrip = true;
  dontPatchELF = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/libexec/codex $out/bin
    cp -r bin codex-path codex-resources codex-package.json $out/libexec/codex/
    # Everything is static musl except the voice component, which uses
    # glibc: on NixOS the loader /lib64/ld-linux-x86-64.so.2 is there only
    # thanks to nix-ld, so we give it the one from Nix. GStreamer and Opus
    # stay its own, via $ORIGIN.
    patchelf --set-interpreter ${pkgs.stdenv.cc.bintools.dynamicLinker} \
      $out/libexec/codex/codex-resources/voice/bin/codex-voice-host
    # Links, not wrappers: codex finds bwrap, rg and the rest of the package
    # by walking up from its own executable, as in the upstream layout.
    for tool in codex codex-code-mode-host codex-exec-server; do
      ln -s ../libexec/codex/bin/$tool $out/bin/$tool
    done
    runHook postInstall
  '';

  postInstall = ''
    export HOME=$TMPDIR
    installShellCompletion --cmd codex \
      --bash <($out/bin/codex completion bash) \
      --fish <($out/bin/codex completion fish) \
      --zsh <($out/bin/codex completion zsh)
  '';

  # `codex --version` must report the version of the pin.
  doInstallCheck = true;
  nativeInstallCheckInputs = [ pkgs.versionCheckHook ];

  meta = {
    description = "OpenAI Codex CLI, alpha channel (official binaries)";
    homepage = "https://github.com/openai/codex";
    changelog = "https://github.com/openai/codex/releases/tag/rust-v${pin.version}";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "codex";
    platforms = [ "x86_64-linux" ];
  };
}
