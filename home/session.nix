{ lib, osConfig, pkgs, ... }:

let
  inherit (osConfig.host) laptop;
in
{
  # ══ The desktop services: all start with graphical-session.target ══════
  # (mango-session-start starts it from exec_once, see home/mango.nix)

  # Password dialog for administrator actions (polkit).
  services.polkit-gnome.enable = true;

  # SSH agent: gcr-ssh-agent (with gnome-keyring, hosts/common.nix) is
  # running, but mango starts from SDDM and not from systemd, so kitty and
  # zsh do not receive SSH_AUTH_SOCK and `ssh-add` does not find the agent.
  # Takes effect from the next login.
  home.sessionVariables = lib.mkIf osConfig.services.gnome.gcr-ssh-agent.enable {
    SSH_AUTH_SOCK = "$XDG_RUNTIME_DIR/gcr/ssh";
  };

  # Clipboard history (Mod+V): cliphist records it, wl-clip-persist keeps
  # the last copy alive even when the app that copied it closes.
  services.cliphist = {
    enable = true;
    allowImages = true;
    extraOptions = [ "-max-items" "500" ];
  };
  services.wl-clip-persist = {
    enable = true;
    clipboardType = "regular";
  };

  # Wallpaper with transitions (wallpaper.sh: Mod+Alt+←/→, Mod+Shift+W).
  # At login the wallpaper service (home/mango.nix) puts it back.
  services.awww.enable = true;

  # Removable disks: notification and an entry to mount them, no automount.
  services.udiskie = {
    enable = true;
    automount = false;
    notify = true;
    tray = "never";
  };

  # Night light: Alt+F8 / Alt+F9 and the 󰖔 button in the control centre
  # (nightlight.sh) change the temperature via D-Bus.
  systemd.user.services.wl-gammarelay-rs = {
    Unit = {
      Description = "wl-gammarelay-rs: screen temperature via D-Bus";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "dbus";
      BusName = "rs.wl-gammarelay";
      ExecStart = "${lib.getExe pkgs.wl-gammarelay-rs} run";
      Restart = "on-failure";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # Low battery: warning at 10%, critical at 5% (laptop only).
  services.batsignal = lib.mkIf laptop {
    enable = true;
    extraArgs = [ "-w" "10" "-c" "5" "-d" "0" ];
  };
}
