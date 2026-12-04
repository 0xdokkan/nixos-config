# ══ LearnHarness: the agent harness for studying ══════════════════════
# Not in nixpkgs, nor in llm-agents: upstream only publishes prebuilt
# releases. This wraps the official AppImage with appimageTools (an FHS
# env in bubblewrap), unchanged.
#
# Updates: version, URL and hash are in learnharness.json, which `nixup`
# (all and ai) brings to the latest stable release with
# learnharness-update.sh, like the Codex pin. The in-app updater stays
# idle: electron-updater only acts when $APPIMAGE points at a writable
# AppImage, and the wrapper does not set it.
#
# Electron 44: native Wayland by itself, no ozone flags. Chromium's
# sandbox stays on (the upstream .desktop turns it off with --no-sandbox,
# which inside bubblewrap is not needed).
#
# Chats, knowledge graph, settings and API keys (auth.json) live in
# ~/.config/LearnHarness, outside the store: a rebuild does not touch them.
{ pkgs }:

let
  inherit (pkgs) lib appimageTools;
  pin = lib.importJSON ./learnharness.json;
  pname = "learnharness";
  inherit (pin) version;

  src = pkgs.fetchurl { inherit (pin) url hash; };

  # Only for the .desktop and the icon: the app itself runs from the wrapper.
  contents = appimageTools.extract { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;

  extraInstallCommands = ''
    install -Dm444 ${contents}/learnharness.desktop -t $out/share/applications
    install -Dm444 ${contents}/usr/share/icons/hicolor/512x512/apps/learnharness.png \
      -t $out/share/icons/hicolor/512x512/apps
    # AppRun only exists inside the AppImage: the launcher is the wrapper.
    substituteInPlace $out/share/applications/learnharness.desktop \
      --replace-fail 'Exec=AppRun --no-sandbox %U' 'Exec=learnharness %U'
  '';

  meta = {
    description = "Agent harness for learning: adaptive teaching, practice and a knowledge graph";
    homepage = "https://github.com/amosblomqvist/learnharness";
    changelog = "https://github.com/amosblomqvist/learnharness/releases/tag/v${version}";
    license = lib.licenses.agpl3Only;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "learnharness";
    platforms = [ "x86_64-linux" ];
  };
}
