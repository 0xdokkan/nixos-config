# ╔════════════════════════════════════════════════════════════════════╗
# ║  Everything that is THE SAME on armoredcoreVIP (laptop) and        ║
# ║  armoredcoreVIF (desktop).                                         ║
# ║  The differences (CPU, GPU, battery) live in hosts/<name>/.        ║
# ╚════════════════════════════════════════════════════════════════════╝
{ config, pkgs, ... }:

let
  # ══ The SDDM theme ═══════════════════════════════════════════════════
  # On Arch there was "Candy" (HyDE's Sugar Candy), which is Qt5: SDDM in
  # nixpkgs has been Qt6-only since 25.11 and does not load it.
  # sddm-astronaut DESCENDS from Sugar Candy, is Qt6 and is in nixpkgs: we
  # pass it the same background and the same settings as Candy (the
  # theme.conf from Arch) and the result is the same.
  sddmTheme = pkgs.sddm-astronaut.override {
    embeddedTheme = "astronaut";
    themeConfig = {
      Background = "${../dotfiles/sddm/bg.png}";   # Candy's bg.png
      ScreenWidth = "1920";
      ScreenHeight = "1080";
      CropBackground = "true";
      DimBackground = "0.0";
      FullBlur = "false";
      PartialBlur = "true";
      HaveFormBackground = "true";
      FormPosition = "left";
      BackgroundColor = "#444";
      RoundCorners = "20";
      Font = "Monaspace Argon";
      HourFormat = "hh:mm A";
      DateFormat = "dddd, d of MMMM";
      HeaderText = "码农万岁";
      ForceLastUser = "true";
      PasswordFocus = "true";
      HideCompletePassword = "false";
    };
  };

  # ══ The mango session ════════════════════════════════════════════════
  # mango's .desktop only runs `mango`: no systemd target is started and
  # nobody stops it on exit. The target is started by the mango config
  # (exec_once=mango-session-start, home/mango.nix); this wrapper does the
  # final part: when mango exits it stops the graphical services (waybar,
  # swaync, swayidle...) and cleans up the environment, so the next login
  # starts from scratch.
  mangoSession = pkgs.writeShellApplication {
    name = "mango-session";
    runtimeInputs = [ pkgs.systemd ];
    text = ''
      ${pkgs.mango}/bin/mango "$@" && status=0 || status=$?
      systemctl --user stop mango-session.target || true
      systemctl --user unset-environment WAYLAND_DISPLAY DISPLAY \
        MANGO_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP XDG_SESSION_TYPE || true
      exit "$status"
    '';
  };
  # The same mango package, with the SDDM entry going through the wrapper.
  mangoPackage = pkgs.symlinkJoin {
    name = "mango-session-${pkgs.mango.version}";
    paths = [ pkgs.mango mangoSession ];
    postBuild = ''
      rm $out/share/wayland-sessions/mango.desktop
      substitute ${pkgs.mango}/share/wayland-sessions/mango.desktop \
        $out/share/wayland-sessions/mango.desktop \
        --replace-fail 'Exec=mango' 'Exec=${mangoSession}/bin/mango-session'
    '';
    passthru.providedSessions = [ "mango" ];
  };

  # ══ The libvirt secrets key, without the TPM ═════════════════════════
  # libvirt creates it with `systemd-creds encrypt` and the defaults: if
  # there is a TPM, the key stays bound to the TPM. All it takes is the
  # Security Chip switched off or a BIOS update (the PCRs change) and
  # libvirtd no longer starts (status=243/CREDENTIALS: this happened on
  # the T470s from 24 October 2026, and every switch ended with
  # "failed (status 4)"). This version uses only the host key in
  # /var/lib/systemd/credential.secret.
  # /var/lib/libvirt/secrets held only the key, no secrets: binding it
  # to the TPM protected nothing and made libvirtd fragile.
  # The system-baseline check in the flake verifies that the upstream
  # unit still writes the same file with the same name.
  libvirtSecretKey = pkgs.writeShellScript "virt-secret-init-encryption-host-key" ''
    set -o errexit -o nounset -o pipefail
    ${pkgs.coreutils}/bin/dd if=/dev/random status=none bs=32 count=1 \
      | ${config.systemd.package}/bin/systemd-creds encrypt --with-key=host \
          --name=secrets-encryption-key - /var/lib/libvirt/secrets/secrets-encryption-key
  '';
in
{
  imports = [ ./options.nix ];   # host.laptop: every host declares it

  # ══ Nix itself ══════════════════════════════════════════════════════
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nixpkgs.config.allowUnfree = true;   # discord, steam, obsidian, claude-code, nvidia...
  # Cache published by Numtide for llm-agents: it saves compiling Codex.
  # It is one more trusted source of binaries, with signature verification.
  nix.settings.extra-substituters = [ "https://cache.numtide.com" ];
  nix.settings.extra-trusted-public-keys = [
    "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
  ];
  # The system comes from the flake: the "nixos" channel the installer
  # leaves to root is old and nobody uses it. `nix-shell -p` and
  # `nixpkgs#...` already point to the nixpkgs in flake.lock (registry
  # and NIX_PATH).
  nix.channel.enable = false;

  # ══ Automatic store clean-up ════════════════════════════════════════
  # Every rebuild leaves the previous generation behind (that is the
  # rollback). Without this, /nix/store grows forever. Every week:
  # generations older than 14 days go, then a gc of what nobody uses any
  # more. (The ACTIVE generation and the recent ones always stay.)
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
    persistent = true;   # if the PC was off when it was due, it runs at boot
  };
  # Deduplicates identical store files with hardlinks: saves 20-30% of space
  nix.settings.auto-optimise-store = true;
  # Clean-up by hand, whenever you like:
  #   sudo nix-collect-garbage --delete-older-than 7d   (or -d = all but the active one)

  # ══ Boot ════════════════════════════════════════════════════════════
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  # At most 10 generations in the boot menu: /boot is small (1 GB) and
  # every entry carries its own kernel + initrd. The gc above does the rest.
  boot.loader.systemd-boot.configurationLimit = 10;
  # No editing of the kernel command line from the menu: with the editor
  # on (the NixOS default) adding init=/bin/sh is enough to get a root
  # shell without a password. Rollback is still there: you pick a
  # generation from the menu, there is no need to edit it.
  boot.loader.systemd-boot.editor = false;

  # ══ Network (the hostName is per-host) ══════════════════════════════
  networking.networkmanager.enable = true;
  # On Arch iwd is installed but inactive: NetworkManager uses wpa_supplicant.
  # If one day you want iwd, it is one line:
  # networking.networkmanager.wifi.backend = "iwd";
  networking.firewall.enable = true;

  # ══ Localisation ════════════════════════════════════════════════════
  time.timeZone = "Europe/Rome";
  i18n.defaultLocale = "en_US.UTF-8";
  # Keyboard layout: services.xserver.xkb.layout, per-host (the desktop has
  # the default "us", the laptop "it"). The console derives it from there:
  console.useXkbConfig = true;

  # ══ User ════════════════════════════════════════════════════════════
  users.users.dokkan = {
    isNormalUser = true;
    description = "Dokkan";
    extraGroups = [
      "wheel"
      "networkmanager"
      "wireshark"     # packet capture without root (programs.wireshark below)
      "docker"        # = root on the container host, remember that 😄
      "libvirtd"      # virt-manager on qemu:///system without a password
      "librepods"     # may run the librepods wrapper (programs.librepods below)
    ];
    shell = pkgs.zsh;
    initialPassword = "cambiami";   # ← first login: `passwd`!
  };
  programs.zsh.enable = true;   # the login shell must be declared system-wide
                                # (ends up in /etc/shells); the CONFIG is in home/

  # ══ Desktop: mango + SDDM ═══════════════════════════════════════════
  # programs.mango brings with it: the session for SDDM (here with the
  # mango-session wrapper, see above) and the wlr portals (screenshots and
  # screen sharing) + gtk (everything else). XWayland is inside mango.
  # Bar, notifications, lock and the rest of the desktop live in home/ and
  # start with graphical-session.target.
  programs.mango = {
    enable = true;
    package = mangoPackage;
  };
  # Sharing a window (Discord, browsers): the wlr portal asks which one
  # with the first menu it finds in its PATH, rofi included, and without
  # any it cancels in silence: the button seems dead. Since nixpkgs of
  # 2026-12-16 the service has a PATH of its own, without the user's
  # programs. (A screen alone is picked with slurp, already in there.)
  systemd.user.services.xdg-desktop-portal-wlr.path = [ pkgs.rofi ];

  # Passwords, SSH keys and app secrets; it unlocks at the SDDM login.
  # (With niri, programs.niri turned it on; mango does not.)
  services.gnome.gnome-keyring.enable = true;

  # gvfs for Nautilus: Trash, phones (MTP), smb:// and sftp://. Without
  # it, the Trash in the sidebar does not open and "Other Locations"
  # mounts nothing.
  services.gvfs.enable = true;

  # The PAM stack for hyprlock (the lock, configured in home/). I do not
  # use programs.hyprlock because it would turn on hypridle too: idle is
  # handled by swayidle and home/idle.py.
  security.pam.services.hyprlock = { };

  # The idle profiles (AC/battery) need UPower, on the desktop too (which,
  # having no batteries, is treated as running on mains power).
  services.upower.enable = true;

  services.displayManager.sddm = {
    enable = true;
    wayland.enable = true;
    theme = "sddm-astronaut-theme";   # = sddmTheme (in systemPackages below)
    # the QML modules the theme imports must be in the greeter's path
    extraPackages = with pkgs.kdePackages; [ qtsvg qtmultimedia qtvirtualkeyboard ];
  };

  security.polkit.enable = true;   # the agent (polkit-gnome) is in home/, the daemon here
  programs.dconf.enable = true;    # needed by HM dconf.settings (virt-manager)

  # Power profiles (powerprofilesctl). On the laptop, if one day you
  # enable TLP, turn this OFF: they conflict.
  services.power-profiles-daemon.enable = true;

  # Electron apps (discord, obsidian, webcord...) on native wayland.
  # Replaces the various ~/.config/*-flags.conf files from Arch. The
  # helium wrapper reads it too.
  # mango-session-start imports the environment before starting the user
  # services: these variables reach waybar, rofi and the apps too.
  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    QT_QPA_PLATFORM = "wayland;xcb";
    # Like qt.platformTheme.name = "qtct" in home/desktop.nix:
    # qt5ct is also the alias recognised by qt6ct's Qt6 plugin.
    QT_QPA_PLATFORMTHEME = "qt5ct";
    QT_WAYLAND_DISABLE_WINDOWDECORATION = "1";
    QT_AUTO_SCREEN_SCALE_FACTOR = "1";
    MOZ_ENABLE_WAYLAND = "1";
    GDK_SCALE = "1";
  };

  # Apps with Terminal=true in their .desktop (Neovim, htop...)
  # opened from Nautilus/xdg-open: GLib does not know kitty and looks for
  # xdg-terminal-exec first. Without it, "open with nvim" finds no terminal.
  xdg.terminal-exec = {
    enable = true;
    settings.default = [ "kitty.desktop" ];
  };

  environment.systemPackages = with pkgs; [
    vim
    wget
    git
    man-pages            # man 2 open, man 3 printf: syscalls and libc
    man-pages-posix      # man 3p ...: the POSIX pages
    sddmTheme            # SDDM looks for themes in /run/current-system/sw/share/sddm/themes
  ];
  # The "programmer's" man pages (section 3 and the like) of the system
  # packages. The toolchains' man pages come with the devshells.
  documentation.dev.enable = true;

  # ══ Audio (Arch's whole pipewire stack → this block) ════════════════
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    # jack.enable is gone: it is deprecated since NixOS 27.05, because it
    # put pipewire's JACK libraries in LD_LIBRARY_PATH for the whole session
    # (also for downloaded binaries that start through nix-ld). A JACK app
    # is launched with the wrapper:
    #   nix shell nixpkgs#pipewire.jack -c pw-jack <app>
  };

  # ══ Shared hardware ═════════════════════════════════════════════════
  hardware.bluetooth.enable = true;
  # LibrePods: battery, noise control / transparency and ear detection for
  # AirPods (was the AUR package on Arch). The module installs the app and
  # puts a `librepods` with cap_net_admin in /run/wrappers/bin, which only
  # the librepods group can run: the launcher finds that one first.
  # nixpkgs says 0.2.5 where the AUR said 1.0.0rc1, but it is the same
  # Linux app: upstream's 1.0.x tags only changed the Android one.
  # Pair the AirPods first (Bluetooth menu), then open LibrePods from the
  # launcher; it stays in the tray.
  programs.librepods.enable = true;
  services.udisks2.enable = true;      # the daemon; udiskie (client) is in home/
  zramSwap.enable = true;
  # Out of RAM: earlyoom kills the biggest process before everything
  # freezes, with a notification (systembus-notify, started with the
  # session). systemd-oomd is already active, but with the NixOS defaults
  # it watches nothing; turning it on for user sessions is no good here:
  # the apps opened from mango all sit in the session scope, and oomd
  # would kill the whole scope, i.e. mango with all its windows.
  services.earlyoom = {
    enable = true;
    enableNotifications = true;
  };
  # The GPU (Intel or nvidia) is per-host; this is the shared part:
  hardware.graphics.enable = true;
  hardware.graphics.enable32Bit = true;   # steam and 32-bit games

  # ══ Steam ═══════════════════════════════════════════════════════════
  # (dontkillsteam.sh on Mod+Q sends it to the tray instead of closing it)
  programs.steam.enable = true;
  # Feral's GameMode: CPU governor and priorities while a game is running.
  # In Steam, in the launch options: `gamemoderun %command%`. It is not
  # mango's game mode (Mod+Alt+G, gaming.conf), which removes gaps,
  # animations and blur: the two add up.
  programs.gamemode.enable = true;

  # ══ Containers and VMs ══════════════════════════════════════════════
  virtualisation.docker = {
    enable = true;
    # dockerd starts via its socket at the first `docker` command, not at
    # every boot. (Containers with --restart=always, though, do not come
    # back by themselves at boot.)
    enableOnBoot = false;
    # Published ports (-p 8080:80) write their own iptables rules and
    # bypass the NixOS firewall: by default they listen on localhost only.
    # To expose one to the network on purpose: -p 0.0.0.0:8080:80
    # `ip` covers only the default bridge; the second option covers the
    # networks created by hand or by Compose, from their creation on (a
    # network that already exists keeps the old behaviour).
    daemon.settings = {
      ip = "127.0.0.1";
      default-network-opts.bridge."com.docker.network.bridge.host_binding_ipv4" = "127.0.0.1";
    };
    # Every week `docker system prune`: stopped containers, untagged
    # images, unused networks and build cache (images with a tag stay).
    # Like nix.gc for the store. If dockerd was not running, the clean-up
    # starts it.
    autoPrune = {
      enable = true;
      dates = "weekly";
    };
  };
  virtualisation.libvirtd = {
    enable = true;
    qemu.swtpm.enable = true;   # emulated TPM: Windows 11 VMs need it
  };
  # USB sticks inside virt-manager's VMs (SPICE), without root.
  virtualisation.spiceUSBRedirection.enable = true;
  programs.virt-manager.enable = true;   # the GUI; the connection is in home/
  # The secrets key without the TPM (libvirtSecretKey, at the top of the
  # file). It only applies when the key is created: the unit runs only if
  # the file does not exist. To regenerate a key still bound to the TPM:
  #   sudo mv /var/lib/libvirt/secrets/secrets-encryption-key{,.prev}
  #   sudo systemctl restart virt-secret-init-encryption libvirtd
  systemd.services.virt-secret-init-encryption.serviceConfig.ExecStart =
    [ "" "${libvirtSecretKey}" ];

  # ══ VPN ═════════════════════════════════════════════════════════════
  services.mullvad-vpn = {
    enable = true;
    gui.enable = true;   # the default is daemon + CLI only
  };
  # ZeroTier: a virtual network between your own PCs (or with friends).
  # The daemon opens UDP port 9993 by itself; you join a network once:
  #   sudo zerotier-cli join <network-id>   (and authorise it from my.zerotier.com)
  services.zerotierone.enable = true;

  # ══ Disk health and firmware ════════════════════════════════════════
  # SMART warnings also arrive as desktop notifications (swaync), via
  # systembus-notify: the same channel as the earlyoom notifications
  # (earlyoom turns it on). The two modules must agree, otherwise the
  # evaluation fails ("conflicting definition values"). The system bus
  # accepts notifications from any local user: here there is only you.
  services.smartd = {
    enable = true;
    notifications.systembus-notify.enable = true;
  };
  # Firmware updates from LVFS (the T470s BIOS/EC, SSDs, peripherals):
  #   fwupdmgr refresh && fwupdmgr get-updates && fwupdmgr update
  services.fwupd.enable = true;

  # ══ The CTF lifesaver: downloaded FHS binaries just run 🚩 ══════════
  programs.nix-ld.enable = true;

  # wireshark (GUI) with setuid dumpcap + group: on Arch it was wireshark-qt.
  # termshark/tshark live in the ctf devshell.
  programs.wireshark = {
    enable = true;
    package = pkgs.wireshark;
  };

  # ══ Fonts ═══════════════════════════════════════════════════════════
  fonts.packages = with pkgs; [
    monaspace                    # Monaspace Argon: desktop, login and kitty
    nerd-fonts.jetbrains-mono    # was ttf-jetbrains-mono-nerd (just the font!)
    nerd-fonts.symbols-only      # was ttf-nerd-fonts-symbols: p10k is in
                                 # nerdfont-complete mode and Monaspace
                                 # lacks the glyphs → fallback via fontconfig
    noto-fonts-color-emoji       # ttf-apple-emoji is not in nixpkgs
                                 # (Apple licence), this is the standard
    noto-fonts                   # fallback for missing characters
  ];
  fonts.fontconfig.defaultFonts = {
    sansSerif = [ "Monaspace Argon" "Noto Sans" ];
    monospace = [ "Monaspace Argon" "Symbols Nerd Font Mono" ];
    emoji = [ "Noto Color Emoji" ];
  };

  # ══ Postponed on purpose ════════════════════════════════════════════
  # services.flatpak.enable = true;   # it was there on Arch, but almost
  #                                   # everything is in nixpkgs
  # (postgresql: NO — it lives in the per-project devshells, as decided!)
  # services.openssh.enable = true;   # incoming SSH: nobody logs in to
  #                                   # these machines from another one, so
  #                                   # port 22 stays closed. With keys
  #                                   # only: docs/tools.md
  # services.printing.enable = true;  # printing; for driverless network
  #                                   # printers also services.avahi (nssmdns4)
  # Backups: nothing yet. services.restic.backups to an external disk,
  # or Syncthing between the two PCs going through ZeroTier.
  # proton-ge-bin: programs.steam.extraCompatPackages, if a game asks for it.
}
