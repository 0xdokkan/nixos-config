# ══ The flake's checks: `nix flake check` ════════════════════════════
# flake.nix exposes them (checks.<system>) and nixup runs them at every
# update, before building the system. They need no graphical session:
# mango's config and scripts, the pieces of the desktop, idle and lock,
# nixup itself, the Codex and LearnHarness pins, the system settings.
#
# A check with its own test lives in a file next to this one
# (<name>.nix + <name>.py); the ones below read the evaluated
# configuration of the two hosts.
{ self, pkgs, system, nix-index-database }:

let
  inherit (pkgs) lib;

  # The two hosts. The laptop is also the sample for checks that look at
  # a single home: the modules in home/ are the same on both machines.
  vip = self.nixosConfigurations.armoredcoreVIP;
  vif = self.nixosConfigurations.armoredcoreVIF;
  configs = [ vip.config vif.config ];   # always in this order
  homeOf = c: c.home-manager.users.dokkan;
  homes = map homeOf configs;
  isLaptop = c: c.host.laptop;
in
{
  # The mango config with default values (us layout, no host lines):
  # `mango -p` on config.conf and gaming.conf. The real ones of the two
  # hosts, the folders that home/mango.nix links, are built by
  # mango-regressions further down.
  mango-config = import ../home/mango-configs.nix { inherit pkgs; };
  # A host's lines (host.mango.extraConfig, hosts/options.nix) end up in
  # host.conf and go through `mango -p` too: a well-formed monitor rule
  # builds, even next to an option the shared config already sets; a
  # wrong key stops the build.
  mango-host-config =
    let
      withHost = hostConfig: import ../home/mango-configs.nix { inherit pkgs hostConfig; };
      rule = "monitor_rule=name:^DP-1$,width:2560,height:1440,refresh:144,x:0,y:0,scale:1,vrr:1";
      good = withHost ''
        ${rule}
        border_px=3
      '';
      # "refesh": the build must fail, and because of our own check.
      bad = pkgs.testers.testBuildFailure (withHost ''
        monitor_rule=name:^DP-1$,width:2560,height:1440,refesh:144
      '');
    in
    pkgs.runCommand "mango-host-config-checked" { } ''
      grep -qxF ${lib.escapeShellArg rule} ${good}/host.conf
      grep -qx 'border_px=3' ${good}/host.conf
      grep -q 'mango -p: config.conf is not' ${bad}/testBuildFailure.log
      touch "$out"
    '';
  mango-regressions =
    let
      # the REAL folders that home-manager links on each host
      mangoDir = host: (homeOf host.config).xdg.configFile."mango".source;
    in
    pkgs.runCommand "mango-regressions-checked" {
      nativeBuildInputs = [ pkgs.python3 ];
    } ''
      python ${./mango-regressions.py} \
        --laptop ${mangoDir vip} \
        --desktop ${mangoDir vif}
      touch "$out"
    '';
  # The session: SDDM launches the wrapper, the target exists, the
  # keyring and hyprlock's PAM stack are there, no niri and no hypridle.
  mango-session =
    let
      valid = c: let home = homeOf c; in
        c.programs.mango.enable
        && !c.programs.niri.enable
        && !c.services.hypridle.enable
        && c.services.gnome.gnome-keyring.enable
        && c.security.pam.services ? hyprlock
        && lib.elem "mango" c.services.displayManager.sessionData.sessionNames
        && home.systemd.user.targets ? mango-session
        && lib.elem "graphical-session.target"
          home.systemd.user.targets.mango-session.Unit.BindsTo;
      mango = vip.config.programs.mango.package;
      nvidiaProfile = vif.config.environment.etc."nvidia/nvidia-application-profiles-rc.d/50-limit-free-buffer-pool-in-wayland-compositors.json".text;
    in
    assert lib.all valid configs;
    assert (builtins.head (builtins.fromJSON nvidiaProfile).rules).pattern.matches == "mango";
    pkgs.runCommand "mango-session-checked" { } ''
      desktop=${mango}/share/wayland-sessions/mango.desktop
      grep -qx 'Exec=/nix/store/.*/bin/mango-session' "$desktop"
      exec=$(sed -n 's/^Exec=//p' "$desktop")
      test -x "$exec"
      grep -q '/bin/mango "$@"' "$exec"
      test -x ${mango}/bin/mango && test -x ${mango}/bin/mmsg
      touch "$out"
    '';
  # The bind scripts: ShellCheck, fake commands, none missing.
  # gamemode and filesearch have their own tests, older and denser.
  mango-scripts = import ./mango-scripts.nix {
    inherit pkgs;
    scripts = import ../home/mango-scripts.nix { inherit pkgs; };
    home = homeOf vip.config;
  };
  mango-gamemode = import ./gamemode.nix { inherit pkgs; };
  # idle.py with a simulated bus, locker and power manager, plus the
  # check on the line hyprlock prints to confirm the lock.
  idle = import ./idle.nix { inherit pkgs; };
  # The pieces of the desktop are there, on both hosts, and start with
  # the graphical session.
  desktop-integration =
    let
      boundToSession = unit:
        lib.elem "graphical-session.target" unit.Install.WantedBy
        && lib.elem "graphical-session.target" unit.Unit.PartOf;
      valid = c: let home = homeOf c; in
        c.services.upower.enable
        && c.security.polkit.enable
        && c.services.power-profiles-daemon.enable
        && home.programs.waybar.enable
        && home.programs.waybar.systemd.enable
        && home.programs.rofi.enable
        && home.services.swaync.enable
        && home.services.swayosd.enable
        && home.services.polkit-gnome.enable
        && home.services.cliphist.enable
        && home.services.wl-clip-persist.enable
        && home.services.awww.enable
        && home.services.udiskie.enable
        && !home.services.udiskie.automount
        && home.programs.hyprlock.enable
        && home.services.batsignal.enable == isLaptop c
        && boundToSession home.systemd.user.services.idle
        && boundToSession home.systemd.user.services.wljoywake
        && boundToSession home.systemd.user.services.wl-gammarelay-rs
        && boundToSession home.systemd.user.services.wallpaper
        && lib.elem "wallpaper.sh" (map (p: p.meta.mainProgram or "") home.home.packages)
        && home.systemd.user.services.hyprlock.Unit.X-RestartIfChanged == false
        && !(home.systemd.user.services.hyprlock ? Install)
        && home.xdg.desktopEntries ? wifi-qr
        && lib.elem "battery" home.programs.waybar.settings.main.modules-right == isLaptop c
        && !(home.xdg.configFile ? "noctalia/config.toml");
      home = homeOf vip.config;
      idleCommand = home.systemd.user.services.idle.Service.ExecStart;
      lockCommand = home.systemd.user.services.hyprlock.Service.ExecStart;
      joywakeCommand = toString home.systemd.user.services.wljoywake.Service.ExecStart;
      rofiConfig = home.home.file."${home.home.homeDirectory}/.config/rofi/config.rasi".source;
      python = pkgs.python3.withPackages (ps: [ ps.jsonschema ]);
    in
    assert lib.all valid configs;
    pkgs.runCommand "desktop-integration-checked" {
      nativeBuildInputs = [ pkgs.jq python home.programs.rofi.finalPackage home.programs.hyprlock.package ];
    } ''
      export HOME=$TMPDIR XDG_RUNTIME_DIR=$TMPDIR XDG_CACHE_HOME=$TMPDIR
      # Builds the wrappers (ShellCheck included), without starting them.
      test -x ${lib.escapeShellArg idleCommand}
      grep -q 'hyprlock.log' ${lib.escapeShellArg lockCommand}
      # The gamepad watcher's command, stdbuf included: --version answers
      # before it looks for the display.
      ${joywakeCommand} --version | grep -qx '[0-9.]\+'
      jq -e '.[0]["modules-left"] | index("mango/workspaces") != null' \
        ${home.xdg.configFile."waybar/config".source}
      grep -qx 'show_pass = wifi-qr' \
        ${home.xdg.configFile."networkmanager-dmenu/config.ini".source}

      # rofi with a broken theme silently falls back to the default one:
      # the theme it reads must be ours.
      rofi -config ${rofiConfig} -dump-theme > theme
      grep -q 'accent: *rgba ( 122, 162, 247' theme
      grep -q 'width: *440px' theme

      # swaync: the config follows the schema of the installed version.
      python - ${home.xdg.configFile."swaync/config.json".source} \
        ${home.services.swaync.package}/etc/xdg/swaync/configSchema.json <<'PY'
      import json, sys, jsonschema
      config, schema = (json.load(open(path)) for path in sys.argv[1:])
      jsonschema.validators.validator_for(schema)(schema).validate(config)
      PY

      # hyprlock reads the config before looking for the display: errors
      # (options that do not exist) show up even without Wayland.
      hyprlock -c ${home.xdg.configFile."hypr/hyprlock.conf".source} > hyprlock.log 2>&1 || true
      cat hyprlock.log
      grep -q "Couldn't connect to a wayland compositor" hyprlock.log
      if grep -qi 'config error' hyprlock.log; then exit 1; fi
      touch "$out"
    '';
  filesearch = pkgs.runCommand "filesearch-checked" {
    nativeBuildInputs = [ pkgs.python3 pkgs.bash pkgs.coreutils pkgs.gnugrep ];
  } ''
    python ${./filesearch.py} ${../dotfiles/mango/scripts/filesearch.sh}
    touch "$out"
  '';
  lazyvim-nix = import ./lazyvim-nix.nix { inherit pkgs; };
  # fastfetch's 3D snowflake: frames and player in a pty, with a fake
  # fastfetch. Plus the real config: the static logo is the same.
  fastfetch-spin = import ./fastfetch-spin.nix { inherit pkgs; };
  fastfetch-config =
    let
      home = homeOf vip.config;
      spin = home.programs.fastfetch.package;
    in
    pkgs.runCommand "fastfetch-config-checked" { } ''
      # the real fastfetch: it fails if @LOGO@ broke the JSON.
      ${spin.unwrapped}/bin/fastfetch --pipe false --structure Break \
        --config ${home.xdg.configFile."fastfetch/config.jsonc".source} > raw
      strip() { sed -e 's/\x1b\[[0-9;?]*[A-Za-z]//g' -e 's/[[:space:]]*$//' "$1"; }
      strip ${spin.logo.source} | grep -v '^$' > logo
      strip raw > shown
      # every line of the static snowflake appears in the output
      test "$(grep -cFf logo shown)" -ge "$(wc -l < logo)"
      touch "$out"
    '';
  nixup = import ./nixup.nix { inherit pkgs; };
  # The line of nixup that takes the snapshot, tried with the real Nix.
  nixup-snapshot = import ./nixup-snapshot.nix { inherit pkgs; };
  # Menu, choosing ROMs, CUE files and saves, without real games or a GUI.
  retro-suite = pkgs.runCommand "retro-suite-checked" {
    nativeBuildInputs = [ pkgs.python3 ];
  } ''
    export PYTHONDONTWRITEBYTECODE=1
    python ${./retro-suite.py} ${../home/retro-suite.py}
    touch "$out"
  '';
  retro-suite-package = self.packages.${system}.retro-suite;
  # Builds the real wrapper: writeShellApplication runs ShellCheck.
  # The command is never started, so no update or switch in the tests.
  nixup-package = import ../home/nixup.nix {
    inherit pkgs;
    repoPath = "/home/dokkan/nixos-config";
    hostName = "armoredcoreVIP";
  };
  # Codex alpha: the pin script with simulated GitHub and Nix, and the
  # real package at the pinned version (it is downloaded: the same one
  # the rebuild uses). The home of both hosts must use exactly that.
  codex-alpha =
    let
      # The system's pkgs, not the checks': this is the package the rebuild uses.
      codex = import ../home/codex-alpha.nix { inherit (vip) pkgs; };
      usesAlpha = home: lib.any
        (p: (p.name or "") == "codex-keep-awake" && map toString (p.paths or [ ]) == [ codex.outPath ])
        home.home.packages;
    in
    assert lib.all usesAlpha homes;
    pkgs.runCommand "codex-alpha-checked" {
      nativeBuildInputs = [ pkgs.python3 pkgs.bash pkgs.coreutils pkgs.jq ];
    } ''
      export PYTHONDONTWRITEBYTECODE=1 HOME=$TMPDIR
      python ${./codex-alpha.py} ${../home/codex-alpha-update.sh}
      ${codex}/bin/codex --version | grep -qF ${lib.escapeShellArg codex.version}
      touch "$out"
    '';
  # LearnHarness: the pin script with simulated GitHub and Nix, and the
  # real package at the pinned version (the same AppImage the rebuild
  # uses, nothing more is downloaded). Both homes must use exactly that.
  # The app is a GUI: it is not started here.
  learnharness =
    let
      learnharness = import ../home/learnharness.nix { inherit (vip) pkgs; };
      pin = lib.importJSON ../home/learnharness.json;
      usesPinned = home: lib.any (p: p.outPath == learnharness.outPath) home.home.packages;
    in
    assert learnharness.version == pin.version;
    assert lib.all usesPinned homes;
    pkgs.runCommand "learnharness-checked" {
      nativeBuildInputs = [ pkgs.python3 pkgs.bash pkgs.coreutils pkgs.gnugrep pkgs.jq ];
    } ''
      export PYTHONDONTWRITEBYTECODE=1 HOME=$TMPDIR
      python ${./learnharness.py} ${../home/learnharness-update.sh}
      # The launcher entry starts the wrapper, not the AppImage's AppRun.
      grep -qxF 'Exec=learnharness %U' ${learnharness}/share/applications/learnharness.desktop
      test -x ${learnharness}/bin/learnharness
      touch "$out"
    '';
  nix-index-integration =
    let
      expected = nix-index-database.packages.${system}.nix-index-with-db;
    in
    assert lib.all (home:
      home.programs.nix-index.enable
      && home.programs.nix-index.enableZshIntegration
      && !home.programs.nix-index-database.comma.enable
      && home.programs.nix-index.package.outPath == expected.outPath
    ) homes;
    # The integration is verified without downloading the whole DB at
    # every test; the download happens when the home is rebuilt.
    pkgs.runCommand "nix-index-integration-checked" { } ''
      touch "$out"
    '';

  # The system settings from the November 2026 review: the same on both
  # hosts, charge thresholds and early i915 only on the laptop. Plus the
  # libvirt key (hosts/common.nix): the override uses the host key, and
  # the upstream unit still writes and reads the same file under the
  # same name. If upstream changes, the override needs another look:
  # better to find out here than with libvirtd down.
  system-baseline =
    let
      names = c: map (p: p.pname or "") c.environment.systemPackages;
      valid = c:
        c.services.gvfs.enable
        && c.documentation.dev.enable
        && lib.elem "man-pages" (names c)
        && lib.elem "man-pages-posix" (names c)
        && !c.boot.loader.systemd-boot.editor
        && !c.nix.channel.enable
        && c.virtualisation.docker.autoPrune.enable
        && c.services.earlyoom.enable
        # earlyoom and smartd both turn it on: if either changes its
        # mind, evaluation fails right here.
        && c.services.systembus-notify.enable
        && c.programs.gamemode.enable
        && c.virtualisation.libvirtd.qemu.swtpm.enable
        && c.virtualisation.spiceUSBRedirection.enable
        && (c.systemd.services ? battery-charge-threshold) == isLaptop c
        && lib.elem "i915" c.boot.initrd.kernelModules == isLaptop c
        && (homeOf c).home.sessionVariables.SSH_AUTH_SOCK
          == "$XDG_RUNTIME_DIR/gcr/ssh";
      keyScript = c: builtins.elemAt
        c.systemd.services.virt-secret-init-encryption.serviceConfig.ExecStart 1;
      libvirt = vip.config.virtualisation.libvirtd.package;
      units = "${libvirt}/lib/systemd/system";
      key = "/var/lib/libvirt/secrets/secrets-encryption-key";
    in
    assert lib.all valid configs;
    # The other checks trust host.laptop: this pins down who is what.
    assert map isLaptop configs == [ true false ];
    pkgs.runCommand "system-baseline-checked" { } ''
      ${lib.concatMapStrings (c: ''
        grep -q -- '--with-key=host' ${keyScript c}
        grep -q -- '--name=secrets-encryption-key - ${key}' ${keyScript c}
      '') configs}
      grep -q 'ConditionPathExists=!${key}' ${units}/virt-secret-init-encryption.service
      grep -q -- '--name=secrets-encryption-key - ${key}' ${units}/virt-secret-init-encryption.service
      grep -q 'LoadCredentialEncrypted=secrets-encryption-key:${key}' ${units}/libvirtd.service.d/10-secret.conf
      grep -q 'LoadCredentialEncrypted=secrets-encryption-key:${key}' ${units}/virtsecretd.service
      touch "$out"
    '';

  # Every app in xdg.mimeApps has its .desktop file in the home profile.
  # A name that does not exist is no error for anybody: xdg-open silently
  # picks another app (Neovim 0.13 renamed nvim.desktop, and text files
  # opened in calibre). It builds the home profiles, which the rebuild
  # needs anyway.
  default-apps =
    let
      apps = home: lib.unique (lib.concatMap lib.toList
        (lib.attrValues home.xdg.mimeApps.defaultApplications));
    in
    pkgs.runCommand "default-apps-checked" { } ''
      missing=0
      ${lib.concatMapStrings (home: ''
        for app in ${lib.escapeShellArgs (apps home)}; do
          if [ ! -e ${home.home.path}/share/applications/"$app" ]; then
            echo "xdg.mimeApps: $app is not in ${home.home.path}" >&2
            missing=1
          fi
        done
      '') homes}
      [ "$missing" = 0 ]
      touch "$out"
    '';

  # Checks the fonts actually resolved and the generated files, without
  # activating the home or depending on the fonts of the machine that
  # runs the check.
  desktop-settings =
    let
      osConfig = vip.config;
      home = homeOf osConfig;
      fontTestConfig = pkgs.writeText "monaspace-test.conf" ''
        <?xml version="1.0"?>
        <!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
        <fontconfig>
          <dir>${pkgs.monaspace}/share/fonts</dir>
          <include>${osConfig.environment.etc.fonts.source}/conf.d/52-nixos-default-fonts.conf</include>
          <cachedir prefix="xdg">fontconfig</cachedir>
        </fontconfig>
      '';
    in
    assert osConfig.services.upower.enable;
    assert home.gtk.font.name == "Monaspace Argon";
    assert home.qt.platformTheme.name == "qtct";
    assert osConfig.environment.sessionVariables.QT_QPA_PLATFORMTHEME == home.home.sessionVariables.QT_QPA_PLATFORMTHEME;
    pkgs.runCommand "desktop-settings-checked" {
      nativeBuildInputs = [ pkgs.fontconfig pkgs.jq pkgs.ripgrep ];
      FONTCONFIG_FILE = fontTestConfig;
    } ''
      export XDG_CACHE_HOME="$TMPDIR/font-cache"
      for family in sans-serif monospace; do
        test "$(fc-match --format '%{family}' "$family")" = 'Monaspace Argon'
      done
      for ini in ${home.xdg.configFile."qt5ct/qt5ct.conf".source} ${home.xdg.configFile."qt6ct/qt6ct.conf".source}; do
        rg '^general\s*=\s*"Monaspace Argon,10"$' "$ini"
        rg '^fixed\s*=\s*"Monaspace Argon,10"$' "$ini"
      done
      for ini in ${home.xdg.configFile."gtk-3.0/settings.ini".source} ${home.xdg.configFile."gtk-4.0/settings.ini".source}; do
        rg '^gtk-font-name\s*=\s*Monaspace Argon 10$' "$ini"
      done
      touch "$out"
    '';
}
