{ config, lib, osConfig, pkgs, ... }:

let
  # ══ mango: config.conf & co. validated at BUILD TIME ═════════════════
  # (the derivation is in mango-configs.nix: the flake's `checks` use it too)
  # osConfig = the host's NixOS config: the keyboard layout comes from there.
  # If it is not already "us" (the laptop, "it") mango adds "us" as a
  # second layout (Mod+K switches); SDDM and the console keep only the
  # layout declared by the host.
  hostLayout = osConfig.services.xserver.xkb.layout;
  mangoConfigs = import ./mango-configs.nix {
    inherit pkgs;
    layout = hostLayout + lib.optionalString (hostLayout != "us") ",us";
    cursor = { inherit (config.home.pointerCursor) name size; };
    # Monitors and other lines for this PC only (hosts/options.nix).
    hostConfig = osConfig.host.mango.extraConfig;
  };

  # The scripts behind the binds (dotfiles/mango/scripts), in PATH by name.
  scripts = import ./mango-scripts.nix {
    inherit pkgs;
    rofi = config.programs.rofi.finalPackage;
  };

  # The config's exec_once: passes mango's environment (WAYLAND_DISPLAY,
  # DISPLAY, MANGO_INSTANCE_SIGNATURE and the login's) to systemd and
  # dbus, THEN starts the target. In the opposite order the services would
  # start without knowing where the display is. The stop is in the
  # mango-session wrapper (hosts/common.nix).
  sessionStart = pkgs.writeShellApplication {
    name = "mango-session-start";
    runtimeInputs = [ pkgs.dbus pkgs.systemd ];
    text = ''
      dbus-update-activation-environment --systemd --all
      systemctl --user start mango-session.target
    '';
  };
in
{
  # The whole folder: the files include each other with relative paths.
  xdg.configFile."mango".source = mangoConfigs;

  home.packages = [ sessionStart ] ++ lib.attrValues scripts;

  # Wallpaper at login: the last one chosen with wallpaper.sh or, the first
  # time, the stock one (dotfiles/sddm/bg.png). awww-daemon remembers the
  # last image by itself, but only if its cache is there.
  systemd.user.services.wallpaper = {
    Unit = {
      Description = "Desktop wallpaper (wallpaper.sh restore)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" "awww.service" ];
      Wants = [ "awww.service" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${lib.getExe scripts."wallpaper.sh"} restore";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # The session target: it pulls in graphical-session.target, which every
  # desktop service is tied to (waybar, swaync, swayidle...). When mango
  # exits the wrapper stops it, and graphical-session.target, no longer
  # required, stops with it. Same scheme as HM's Hyprland module.
  systemd.user.targets.mango-session = {
    Unit = {
      Description = "mango session";
      Documentation = [ "man:systemd.special(7)" ];
      BindsTo = [ "graphical-session.target" ];
      Wants = [ "graphical-session-pre.target" ];
      After = [ "graphical-session-pre.target" ];
    };
  };
}
