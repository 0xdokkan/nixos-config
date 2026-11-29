# ══ I check del flake: `nix flake check` ═════════════════════════════
# Li espone flake.nix (checks.<system>) e li lancia nixup a ogni
# aggiornamento, prima di costruire il sistema. Girano senza sessione
# grafica: config e script di mango, i pezzi del desktop, idle e lock,
# nixup stesso, il pin di Codex, le impostazioni di sistema.
#
# Chi ha un test suo sta in un file accanto (<nome>.nix + <nome>.py);
# qui sotto restano quelli che leggono la configurazione valutata dei
# due host.
{ self, pkgs, system, nix-index-database }:

let
  inherit (pkgs) lib;

  # I due host. Il portatile è anche il campione per i check che guardano
  # una home sola: i moduli in home/ sono gli stessi sui due pc.
  vip = self.nixosConfigurations.armoredcoreVIP;
  vif = self.nixosConfigurations.armoredcoreVIF;
  configs = [ vip.config vif.config ];   # sempre in quest'ordine
  homeOf = c: c.home-manager.users.dokkan;
  homes = map homeOf configs;
  isLaptop = c: c.host.laptop;
in
{
  # La config di mango con i valori di default (layout us, nessuna riga
  # dell'host): `mango -p` su config.conf e gaming.conf. Quelle vere dei
  # due host, le cartelle che home/mango.nix linka, le costruisce
  # mango-regressions più sotto.
  mango-config = import ../home/mango-configs.nix { inherit pkgs; };
  # Le righe di un host (host.mango.extraConfig, hosts/options.nix)
  # finiscono in host.conf e passano anche loro da `mango -p`: una regola
  # dei monitor scritta bene si builda, anche insieme a un'opzione che la
  # config condivisa imposta già; una chiave sbagliata ferma il build.
  mango-host-config =
    let
      withHost = hostConfig: import ../home/mango-configs.nix { inherit pkgs hostConfig; };
      rule = "monitor_rule=name:^DP-1$,width:2560,height:1440,refresh:144,x:0,y:0,scale:1,vrr:1";
      good = withHost ''
        ${rule}
        border_px=3
      '';
      # "refesh": il build deve fallire, e per mano del nostro controllo.
      bad = pkgs.testers.testBuildFailure (withHost ''
        monitor_rule=name:^DP-1$,width:2560,height:1440,refesh:144
      '');
    in
    pkgs.runCommand "mango-host-config-checked" { } ''
      grep -qxF ${lib.escapeShellArg rule} ${good}/host.conf
      grep -qx 'border_px=3' ${good}/host.conf
      grep -q 'mango -p: config.conf non' ${bad}/testBuildFailure.log
      touch "$out"
    '';
  mango-regressions =
    let
      # le cartelle VERE che home-manager linka su ciascun host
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
  # La sessione: SDDM lancia il wrapper, il target esiste, keyring e
  # PAM di hyprlock ci sono, niente niri né hypridle.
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
  # Gli script dei bind: ShellCheck, comandi finti, nessuno mancante.
  # gamemode e filesearch hanno i loro test, più vecchi e più fitti.
  mango-scripts = import ./mango-scripts.nix {
    inherit pkgs;
    scripts = import ../home/mango-scripts.nix { inherit pkgs; };
    home = homeOf vip.config;
  };
  mango-gamemode = import ./gamemode.nix { inherit pkgs; };
  # idle.py con bus, locker e power manager simulati, più il controllo
  # sulla riga con cui hyprlock conferma il lock.
  idle = import ./idle.nix { inherit pkgs; };
  # I pezzi del desktop ci sono, su entrambi gli host, e partono con
  # la sessione grafica.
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
      rofiConfig = home.home.file."${home.home.homeDirectory}/.config/rofi/config.rasi".source;
      python = pkgs.python3.withPackages (ps: [ ps.jsonschema ]);
    in
    assert lib.all valid configs;
    pkgs.runCommand "desktop-integration-checked" {
      nativeBuildInputs = [ pkgs.jq python home.programs.rofi.finalPackage home.programs.hyprlock.package ];
    } ''
      export HOME=$TMPDIR XDG_RUNTIME_DIR=$TMPDIR XDG_CACHE_HOME=$TMPDIR
      # Costruisce i wrapper (incluso ShellCheck), senza avviarli.
      test -x ${lib.escapeShellArg idleCommand}
      grep -q 'hyprlock.log' ${lib.escapeShellArg lockCommand}
      jq -e '.[0]["modules-left"] | index("mango/workspaces") != null' \
        ${home.xdg.configFile."waybar/config".source}
      grep -qx 'show_pass = wifi-qr' \
        ${home.xdg.configFile."networkmanager-dmenu/config.ini".source}

      # rofi con un tema rotto torna in silenzio a quello di default:
      # il tema letto deve essere il nostro.
      rofi -config ${rofiConfig} -dump-theme > theme
      grep -q 'accent: *rgba ( 122, 162, 247' theme
      grep -q 'width: *440px' theme

      # swaync: la config rispetta lo schema della versione installata.
      python - ${home.xdg.configFile."swaync/config.json".source} \
        ${home.services.swaync.package}/etc/xdg/swaync/configSchema.json <<'PY'
      import json, sys, jsonschema
      config, schema = (json.load(open(path)) for path in sys.argv[1:])
      jsonschema.validators.validator_for(schema)(schema).validate(config)
      PY

      # hyprlock legge la config prima di cercare il display: gli
      # errori (opzioni inesistenti) arrivano anche senza Wayland.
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
  # Il fiocco 3D di fastfetch: fotogrammi e player in un pty, con un
  # fastfetch finto. Più la config vera: il logo statico è lo stesso.
  fastfetch-spin = import ./fastfetch-spin.nix { inherit pkgs; };
  fastfetch-config =
    let
      home = homeOf vip.config;
      spin = home.programs.fastfetch.package;
    in
    pkgs.runCommand "fastfetch-config-checked" { } ''
      # fastfetch vero: fallisce se @LOGO@ ha rotto il JSON.
      ${spin.unwrapped}/bin/fastfetch --pipe false --structure Break \
        --config ${home.xdg.configFile."fastfetch/config.jsonc".source} > raw
      strip() { sed -e 's/\x1b\[[0-9;?]*[A-Za-z]//g' -e 's/[[:space:]]*$//' "$1"; }
      strip ${spin.logo.source} | grep -v '^$' > logo
      strip raw > shown
      # tutte le righe del fiocco statico compaiono nell'output
      test "$(grep -cFf logo shown)" -ge "$(wc -l < logo)"
      touch "$out"
    '';
  nixup = import ./nixup.nix { inherit pkgs; };
  # La riga di nixup che prende lo snapshot, provata con il Nix vero.
  nixup-snapshot = import ./nixup-snapshot.nix { inherit pkgs; };
  # Menu, associazione ROM, CUE e salvataggi, senza giochi né GUI reali.
  retro-suite = pkgs.runCommand "retro-suite-checked" {
    nativeBuildInputs = [ pkgs.python3 ];
  } ''
    export PYTHONDONTWRITEBYTECODE=1
    python ${./retro-suite.py} ${../home/retro-suite.py}
    touch "$out"
  '';
  retro-suite-package = self.packages.${system}.retro-suite;
  # Costruisce il wrapper vero: writeShellApplication esegue ShellCheck.
  # Il comando non viene avviato, quindi nessun update/switch nei test.
  nixup-package = import ../home/nixup.nix {
    inherit pkgs;
    repoPath = "/home/dokkan/nixos-config";
    hostName = "armoredcoreVIP";
  };
  # Codex alpha: lo script del pin con GitHub e Nix simulati, e il
  # pacchetto vero alla versione del pin (lo scarica: è lo stesso del
  # rebuild). La home di entrambi gli host deve usare proprio lui.
  codex-alpha =
    let
      # I pkgs del sistema, non quelli dei check: è il pacchetto del rebuild.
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
    # L'integrazione viene verificata senza scaricare l'intero DB
    # a ogni test; il download avviene nel rebuild della home.
    pkgs.runCommand "nix-index-integration-checked" { } ''
      touch "$out"
    '';

  # Le impostazioni di sistema della review di novembre 2026: uguali
  # sui due host, soglie di carica e i915 precoce solo sul portatile.
  # Più la chiave di libvirt (hosts/common.nix): l'override usa la
  # chiave dell'host, e l'unità upstream scrive e legge ancora lo
  # stesso file con lo stesso nome. Se upstream cambia, l'override
  # va rivisto: meglio scoprirlo qui che con libvirtd fermo.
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
        # earlyoom e smartd lo accendono entrambi: se uno dei due
        # cambia idea, qui la valutazione fallisce subito.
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
    # Gli altri check si fidano di host.laptop: qui si fissa chi è cosa.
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

  # Verifica i font realmente risolti e i file generati, senza attivare
  # la home o dipendere dai font della macchina che esegue il check.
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
