{ config, lib, pkgs, ... }:

let
  desktopFont = "Monaspace Argon";
  # Qt requires the QFont value in quotes even in the INI file.
  qtFonts = {
    general = ''"${desktopFont},10"'';
    fixed = ''"${desktopFont},10"'';
  };

  # ══ The desktop's GTK theme: HyDE's "Tokyo-Night" (= Tokyonight-Storm ════
  # ══ by Fausto-Korpsvart), vendored in dotfiles/gtk/ ════════════════════
  # nixpkgs removed tokyonight-gtk-theme (it depended on gtk-engine-murrine),
  # so we package it ourselves: home-manager wants a package with
  # share/themes/<name>/gtk-{3,4}.0 and for GTK4 (nautilus, libadwaita)
  # imports it from ~/.config/gtk-4.0/gtk.css; the relative url('assets/…')
  # paths in the css resolve inside the package. It is what makes Nautilus
  # dark purple on the desktop PC.
  tokyoNightGtk = pkgs.runCommandLocal "tokyo-night-gtk-theme" { } ''
    mkdir -p $out/share/themes/Tokyo-Night
    cp -r ${../dotfiles/gtk/Tokyo-Night}/. $out/share/themes/Tokyo-Night/
  '';

  # ══ Images → Loupe, videos → mpv (xdg.mimeApps below) ════════════════
  # mimeapps.list has no wildcards ("image/*" does not exist): one entry
  # per type. Without these an image opens in GIMP or in a browser,
  # whichever GLib finds first. Where a format has two names in use (the
  # old x- one and the registered one) both are listed.
  imageTypes = map (t: "image/${t}") [
    "png" "jpeg" "gif" "webp" "avif" "heic" "heif" "jxl" "bmp" "tiff" "svg+xml"
  ];
  videoTypes = map (t: "video/${t}") [
    "mp4" "x-matroska" "matroska" "webm" "quicktime" "x-msvideo" "vnd.avi"
    "mpeg" "mp2t" "x-flv" "ogg" "3gpp" "x-ms-wmv"
  ];

  # ══ Discord 1.0.171: "Cannot find module 'discord_desktop_core'" ══════
  # The new Discord hosts only load the modules nixpkgs stages in the store
  # when build_info.json sets disableUpdater and localModulesRoot
  # (NixOS/nixpkgs#587050). Fixed by NixOS/nixpkgs#596428, merged on
  # 2026-12-02 but not yet in nixos-unstable on 2026-12-04: until then this
  # applies the same patch. Once nixpkgs has it, the rebuild warns and the
  # plain package is used: then delete this block.
  discord =
    let
      upstream = pkgs.discord;
      fixedUpstream = lib.hasInfix "localModulesRoot" (upstream.unwrappedDiscord.postInstall or "");
    in
    if fixedUpstream then
      lib.warn "home/desktop.nix: nixpkgs now fixes Discord's modules (NixOS/nixpkgs#596428), delete the local patch" upstream
    else
      upstream.override {
        unwrappedDiscord = upstream.unwrappedDiscord.overrideAttrs (old: {
          nativeBuildInputs = old.nativeBuildInputs ++ [ pkgs.jq ];
          postInstall = (old.postInstall or "") + ''
            for app in $out/opt/*/; do
              jq --arg root "''${app}modules" '. + { disableUpdater: true, localModulesRoot: $root }' \
                "$app/resources/build_info.json" > build_info.json
              install -m444 build_info.json "$app/resources/build_info.json"
            done
          '';
        });
      };
in
{
  # mango (config, session, scripts): home/mango.nix

  # ══ The wayland tools that mango's binds and the scripts use ════════
  home.packages = with pkgs; [
    # screenshot pipeline (bind Mod+Ctrl+P)
    grim
    slurp
    swappy
    # wl-copy/wl-paste are also needed by nvim and by terminal scripts.
    # The history is cliphist (home/session.nix).
    wl-clipboard
    # brightness/audio from the terminal; volume and OSD are swayosd
    brightnessctl
    pamixer
    pavucontrol
    # media (bind XF86AudioPlay & co.)
    playerctl
    # notifications from scripts
    libnotify
    # File search helper (Mod+Shift+E): dmenu results opened via MIME.
    xdg-utils
    gnugrep
    # dontkillsteam.sh: unmaps Steam's X11 window
    xdotool
    # WITHOUT this, no icon of the apps below is found: it is what puts
    # share/icons/hicolor/index.theme in the user profile, and whoever
    # looks up an icon by name (rofi, Qt, GTK) without an index.theme does
    # not even look in the folder. Found out at the first boot: only steam
    # (system profile, which does have the index) and helium (absolute
    # path in its .desktop) showed up.
    hicolor-icon-theme

    # ══ Apps (from Arch's `pacman -Qe`, rules in dotfiles/mango/rules.conf) ════
    # browsers — librewolf is the default (xdg.mimeApps below), firefox is
    # Mod+F, helium (PDF) is below as programs.helium
    librewolf
    firefox
    tor-browser
    # editor: neovim (dev.nix), Mod+C opens `kitty nvim`. vscode was removed.
    # chat
    webcord
    discord   # the let binding above (patched), not pkgs.discord
    # study / notes / books
    obsidian
    anki-bin
    calibre
    # AI tutor (official AppImage, pinned in learnharness.nix)
    (import ./learnharness.nix { inherit pkgs; })
    # office (fresh/still no longer exist upstream: -stable is the only name)
    libreoffice-stable
    onlyoffice-desktopeditors
    # media & graphics
    qbittorrent
    gimp
    cava
    # image viewer and video player (on Arch: the eog and Clapper flatpaks);
    # they open on double click, see imageTypes/videoTypes above
    loupe
    mpv
    # dev GUI (the toolchains stay in the devshells)
    godot
    # games (steam is system-wide: hosts/common.nix)
    vintagestory
    # file manager: nautilus = "Files" in Spotlight, as on the desktop PC
    # (Mod+E). The apps' file picker is the gtk portal's, not nautilus.
    # Mod+Shift+E remains the file search; Mod+E opens the file manager.
    nautilus
    # archives: ark, and nautilus opens them from there. file-roller would
    # be the GNOME alternative.
    kdePackages.ark
  ];

  # ══ GTK: purple Tela icons, Monaspace Argon, Tokyo-Night theme ══════
  # Bar, rofi, notifications and lock take their colours from
  # home/palette.nix; for GTK apps (nautilus first of all) the desktop PC's
  # look comes from these three things, which HM writes to
  # gtk-3.0/settings.ini, gtk-4.0/settings.ini + gtk.css, and to dconf
  # (org/gnome/desktop/interface: GTK4 apps read it via the portal).
  # hicolor (above) is still needed: without its index.theme no per-app
  # icon is found, whichever theme you choose.
  gtk = {
    enable = true;
    theme = {
      name = "Tokyo-Night";
      package = tokyoNightGtk;
    };
    # with stateVersion ≥ 26.05 gtk4 does NOT inherit gtk.theme: it has to
    # be spelled out
    gtk4.theme = {
      name = "Tokyo-Night";
      package = tokyoNightGtk;
    };
    iconTheme = {
      name = "Tela-circle-purple";
      # the default package only builds the blue variant
      package = pkgs.tela-circle-icon-theme.override { colorVariants = [ "purple" ]; };
    };
    font = {
      name = desktopFont;
      size = 10;
      package = pkgs.monaspace;
    };
    colorScheme = "dark";   # prefer-dark, as in the desktop PC's dconf
  };

  # GTK already propagates the UI font to dconf; this covers the
  # monospace font.
  dconf.settings."org/gnome/desktop/interface".monospace-font-name = "${desktopFont} 10";

  # Installs BOTH plugins: the QT_QPA_PLATFORMTHEME variable alone is
  # not enough.
  qt = {
    enable = true;
    platformTheme.name = "qtct";
    qt5ctSettings.Fonts = qtFonts;
    qt6ctSettings.Fonts = qtFonts;
  };

  # ══ Cursor: Bibata-Modern-Ice at 20px, as it was on Arch ════════════
  # The module propagates it everywhere in one go: GTK (settings.ini),
  # Qt/X11 (~/.icons/default + XCURSOR_*), and mango (theme.conf generated
  # by home/mango.nix with the same values). No theme packages besides
  # this one: it is functional, like the icons.
  home.pointerCursor = {
    enable = true;   # recent HM wants it explicit (otherwise a warning)
    name = "Bibata-Modern-Ice";
    package = pkgs.bibata-cursors;
    size = 20;
    gtk.enable = true;
  };

  # The old shells are in the git history: DMS up to commit 66176da,
  # Noctalia up to the move to mango (October 2026). Their local state
  # in ~/.local/state is not deleted.

  # Helium (helium-flake input in flake.nix, HM module in sharedModules).
  # The wrapper adds --ozone-platform-hint=auto by itself when it sees
  # NIXOS_OZONE_WL, which the system exports: native wayland, no flags here.
  programs.helium.enable = true;

  # virt-manager: connects to qemu:///system by itself, otherwise the
  # window is empty. (requires programs.dconf system-wide ✓)
  dconf.settings."org/virt-manager/virt-manager/connections" = {
    autoconnect = [ "qemu:///system" ];
    uris = [ "qemu:///system" ];
  };

  # ══ Terminal ════════════════════════════════════════════════════════
  # home-manager GENERATES kitty.conf from these options (the file cannot
  # be linked as it was: HM itself writes ~/.config/kitty/kitty.conf).
  programs.kitty = {
    enable = true;
    settings = {
      # The font by PostScript name, unambiguous: nixpkgs `monaspace` also
      # installs the Var/Frozen/NF variants with the same prefix.
      # (system-wide package in fonts.packages; `fc-list : postscriptname`)
      font_family = "postscript_name=MonaspaceArgon-Regular";
      font_size = 9;
      enable_audio_bell = false;
      window_padding_width = 25;
      bold_font = "auto";
      italic_font = "auto";
      bold_italic_font = "auto";
    };
    keybindings = {
      "shift+enter" = "send_text all \\e\\r";
    };
    # the Tokyo Night Storm theme, as it was on Arch
    extraConfig = "include theme.conf";
  };
  xdg.configFile."kitty/theme.conf".source = ../dotfiles/kitty/theme.conf;

  # ══ The other dotfiles ══════════════════════════════════════════════
  # cava: only the custom gradient (the rest are the defaults)
  xdg.configFile."cava/config".source = ../dotfiles/cava/config;

  # swappy: absolute path → generated, so it follows home.homeDirectory.
  # (on Arch the format had been left "expanded" by a save from the GUI:
  #  here it goes back to being a strftime pattern)
  xdg.configFile."swappy/config".text = ''
    [Default]
    save_dir=${config.home.homeDirectory}/Pictures/Screenshots
    save_filename_format=%y%m%d_%Hh%Mm%Ss_screenshot.png
  '';
  # the folder must exist: swappy and screenshot.sh use it
  home.file."Pictures/Screenshots/.keep".text = "";

  # hyprlock: home/lock.nix (Mod+L).
  # fastfetch: dotfiles/fastfetch (config + images), wiring in shell.nix.
  # .gdbinit: in dev.nix 🚩

  # ══ XDG: user folders and default apps (was ~/.config/mimeapps.list) ═════
  xdg.userDirs = {
    enable = true;
    createDirectories = true;
    extraConfig.XDG_PROJECTS_DIR = "${config.home.homeDirectory}/Projects";
  };

  xdg.mimeApps = {
    enable = true;
    defaultApplications = lib.genAttrs imageTypes (_: "org.gnome.Loupe.desktop")
    // lib.genAttrs videoTypes (_: "mpv.desktop")
    // {
      "text/html"                = "librewolf.desktop";
      "x-scheme-handler/http"    = "librewolf.desktop";
      "x-scheme-handler/https"   = "librewolf.desktop";
      "x-scheme-handler/about"   = "librewolf.desktop";
      "x-scheme-handler/unknown" = "librewolf.desktop";
      # folders → nautilus: the notifications ("open folder" on downloads),
      # filesearch.sh and xdg-open use it. Without it, they open in kitty.
      "inode/directory"          = "org.gnome.Nautilus.desktop";
      # PDFs and comics → helium, as on Arch
      "application/pdf"               = "helium.desktop";
      "application/x-ext-pdf"         = "helium.desktop";
      "application/x-bzpdf"           = "helium.desktop";
      "application/x-gzpdf"           = "helium.desktop";
      "application/vnd.comicbook+zip" = "helium.desktop";
      "application/vnd.comicbook-rar" = "helium.desktop";
      "application/json"         = "nvim.desktop";
      "application/x-zerosize"   = "nvim.desktop";
      "text/plain"               = "nvim.desktop";
      "text/markdown"            = "nvim.desktop";
      "text/x-csrc"              = "nvim.desktop";
      "text/x-c++src"            = "nvim.desktop";
      "text/x-python"            = "nvim.desktop";
      "text/x-shellscript"       = "nvim.desktop";
    };
  };
}
