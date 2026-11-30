{ config, pkgs, ... }:

let
  p = import ./palette.nix;

  # Password and QR of the active Wi-Fi network. Only on explicit request:
  # no files, logs, clipboard or shell history. The window has the app-id
  # dedicated to mango's privacy rule (rules.conf: shield_when_capture),
  # so in screencasts it is a black rectangle.
  wifiQr = pkgs.writeShellApplication {
    name = "wifi-qr";
    text = ''
      exec ${pkgs.kitty}/bin/kitty --class wifi-qr --title 'Wi-Fi QR' \
        --hold --env PAGER= ${pkgs.networkmanager}/bin/nmcli device wifi show-password
    '';
  };

  # A small box in the centre: ">" prompt and a list with icons (Tela).
  # The background is slightly transparent: mango puts the blur behind it.
  theme = pkgs.writeText "tokyonight-storm.rasi" ''
    * {
        bg:        #${p.bgDark}eb;
        bg-alt:    #${p.bg};
        fg:        #${p.fg};
        dim:       #${p.comment};
        accent:    #${p.blue};
        on-accent: #${p.bgDarker};
        urgent:    #${p.red};
        background-color: transparent;
        text-color: @fg;
        font: "Monaspace Argon 11";
    }
    window {
        location: center;
        anchor: center;
        width: 440px;
        padding: 12px;
        border: 2px;
        border-color: @accent;
        border-radius: 10px;
        background-color: @bg;
    }
    mainbox {
        spacing: 10px;
        children: [ inputbar, message, listview ];
    }
    inputbar {
        padding: 8px 12px;
        spacing: 8px;
        border-radius: 8px;
        background-color: @bg-alt;
        children: [ prompt, entry ];
    }
    prompt {
        text-color: @accent;
    }
    entry {
        placeholder: "search";
        placeholder-color: @dim;
        cursor: text;
    }
    message {
        padding: 6px 10px;
        border-radius: 8px;
        background-color: @bg-alt;
    }
    textbox {
        text-color: @fg;
    }
    listview {
        lines: 8;
        columns: 1;
        dynamic: true;
        fixed-height: false;
        scrollbar: false;
        spacing: 4px;
    }
    element {
        padding: 6px 10px;
        spacing: 10px;
        border-radius: 6px;
    }
    element normal.normal, element alternate.normal {
        background-color: transparent;
        text-color: @fg;
    }
    element normal.active, element alternate.active {
        text-color: @accent;
    }
    element normal.urgent, element alternate.urgent {
        text-color: @urgent;
    }
    element selected.normal, element selected.active {
        background-color: @accent;
        text-color: @on-accent;
    }
    element selected.urgent {
        background-color: @urgent;
        text-color: @on-accent;
    }
    element-icon {
        size: 22px;
        vertical-align: 0.5;
    }
    element-text {
        vertical-align: 0.5;
        text-color: inherit;
    }
  '';
in
{
  # ══ rofi: launcher (Mod+Space) and all the desktop's menus ═══════════
  programs.rofi = {
    enable = true;
    theme = "${theme}";
    settings = {
      terminal = "kitty";
      modi = "drun,run,window";
      show-icons = true;
      icon-theme = config.gtk.iconTheme.name;
      display-drun = ">";
      display-run = ">";
      display-window = ">";
      drun-display-format = "{name}";
    };
  };

  home.packages = [
    wifiQr
    pkgs.networkmanager_dmenu   # wifi: click on the bar, button in the control centre
    pkgs.bzmenu                 # bluetooth: same
  ];

  # Searching "Wi-Fi QR" in rofi, a middle click on the wifi in the bar,
  # the button in the control centre or "show password" in the wifi menu.
  xdg.desktopEntries.wifi-qr = {
    name = "Wi-Fi QR";
    comment = "Show the password and QR of the active Wi-Fi network in a private window";
    exec = "${wifiQr}/bin/wifi-qr";
    icon = "network-wireless";
    terminal = false;
    categories = [ "Network" "Utility" ];
    settings.StartupWMClass = "wifi-qr";
  };

  # networkmanager_dmenu adds -dmenu and the prompt by itself.
  xdg.configFile."networkmanager-dmenu/config.ini".text = ''
    [dmenu]
    dmenu_command = rofi -i
    prompt = wifi
    compact = True
    highlight = True
    wifi_icons = 󰤯󰤟󰤢󰤥󰤨
    format = {icon}  {name}  {sec}
    list_saved = False

    [dmenu_passphrase]
    obscure = True
    show_pass = wifi-qr

    [editor]
    terminal = kitty
    gui_if_available = True

    [nmdm]
    rescan_delay = 5
  '';
}
