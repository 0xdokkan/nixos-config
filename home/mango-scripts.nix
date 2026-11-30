# The scripts in dotfiles/mango/scripts as commands in PATH, each with
# its dependencies (runtimeInputs) and checked by ShellCheck at build
# time. mango's binds, waybar and swaync call them by name
# (wallpaper.sh, powermenu.sh...). It is a function of its own because
# `checks` in the flake uses it too.
{ pkgs
, rofi ? pkgs.rofi
, wallpaper ? ../dotfiles/sddm/bg.png
}:

let
  script = name: runtimeInputs: extra: pkgs.writeShellApplication ({
    inherit name runtimeInputs;
    # writeShellApplication already adds its shebang and set -euo pipefail.
    text = pkgs.lib.removePrefix "#!/usr/bin/env bash\n"
      (builtins.readFile (../dotfiles/mango/scripts + "/${name}"));
  } // extra);
  only = name: runtimeInputs: script name runtimeInputs { };
in
with pkgs;
{
  "dontkillsteam.sh" = only "dontkillsteam.sh" [ mango jq xdotool ];
  "windowpin.sh" = only "windowpin.sh" [ mango jq ];
  "keyboardswitch.sh" = only "keyboardswitch.sh" [ mango jq libnotify ];
  "gamemode.sh" = only "gamemode.sh" [ mango coreutils util-linux libnotify ];
  "filesearch.sh" = only "filesearch.sh" [ fd rofi coreutils gnugrep xdg-utils ];
  "screenshot.sh" = only "screenshot.sh" [ grim slurp swappy wl-clipboard mango jq coreutils libnotify ];
  "wallpaper.sh" = script "wallpaper.sh" [ awww rofi findutils coreutils libnotify ] {
    runtimeEnv.WALLPAPER_DEFAULT = "${wallpaper}";
  };
  "powermenu.sh" = only "powermenu.sh" [ rofi mango systemd ];
  "clipboard.sh" = only "clipboard.sh" [ cliphist rofi wl-clipboard ];
  "cheatsheet.sh" = only "cheatsheet.sh" [ gawk rofi ];
  "nightlight.sh" = only "nightlight.sh" [ systemd gawk ];
}
