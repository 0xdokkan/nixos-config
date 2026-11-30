{ ... }:

{
  imports = [
    ./desktop.nix   # apps, GTK/Qt, cursor, kitty and other dotfiles
    ./mango.nix     # the compositor: validated config, systemd session
    ./waybar.nix    # the bar
    ./rofi.nix      # launcher and menus (wifi, bluetooth, Wi-Fi QR)
    ./retro-suite.nix # library for Metroid and Castlevania
    ./notifications.nix # swaync (notifications, control centre) and swayosd
    ./lock.nix      # hyprlock and AC/battery idle
    ./session.nix   # polkit, clipboard, wallpaper, night light, disks, battery
    ./shell.nix     # zsh + p10k + CLI belt
    ./dev.nix       # git, editor, everyday dev
    ./maintenance.nix # assisted system update (nixup)
  ];

  home.username = "dokkan";
  home.homeDirectory = "/home/dokkan";

  # let home-manager manage itself
  programs.home-manager.enable = true;

  # Same story as system.stateVersion: set it once and never touch it again.
  home.stateVersion = "26.05";
}
