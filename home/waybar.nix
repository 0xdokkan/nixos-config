{ lib, osConfig, ... }:

let
  p = import ./palette.nix;
  inherit (osConfig.host) laptop;
in
{
  # ══ waybar: the bar (Ctrl+Alt+W hides it) ═══════════════════════════
  # A single strip with a thin border, detached from the screen edges,
  # made like a terminal window: same colours (Tokyo Night Storm), same
  # transparency. A single accent colour, blue.
  #   left      the snowflake (click: launcher), the tags 1–9 and 0 as
  #             numbers (the active one in a filled box, the empty ones
  #             dim) and the title of the focused window
  #   centre    day, date and time
  #   right     tray, CPU and RAM (dim icons, which light up above the
  #             threshold), clipboard, network, bluetooth, volume, battery
  #             (laptop), power
  # No app icons: tried (in colour and as glyphs), they were not
  # convincing. The tags and the title come from waybar's modules for
  # mango, which talk to its IPC (MANGO_INSTANCE_SIGNATURE, imported
  # into the session by mango-session-start).
  programs.waybar = {
    enable = true;
    systemd.enable = true;   # starts with graphical-session.target
    settings.main = {
      layer = "top";
      position = "top";
      height = 30;
      margin-top = 6;
      margin-left = 8;
      margin-right = 8;
      spacing = 0;

      modules-left = [ "custom/launcher" "mango/workspaces" "mango/window" ];
      modules-center = [ "clock" ];
      modules-right = [
        "tray"
        "cpu"
        "memory"
        "custom/clipboard"
        "network"
        "bluetooth"
        "pulseaudio"
      ] ++ lib.optional laptop "battery" ++ [
        "custom/power"
      ];

      "custom/launcher" = {
        format = "<big></big>";
        tooltip-format = "Launch an app";
        on-click = "rofi -show drun";
      };

      # The tags as numbers, the tenth is 0 (Mod+0). In the overview mango
      # has a single tag and the module shows one button only.
      "mango/workspaces" = {
        format = "{icon}";
        format-icons = lib.genAttrs (map toString (lib.range 1 9)) lib.id // {
          "10" = "0";
        };
        overview-label = "OVERVIEW";
        on-click = "activate";
      };

      # The title of the focused window, without an icon.
      "mango/window" = {
        format = "{title}";
        max-length = 40;
      };

      # "Sunday 29 November  23:41"; the calendar in the tooltip.
      clock = {
        format = "{:%A %d %B   <span color='#${p.fg}'><b>%H:%M</b></span>}";
        tooltip-format = "<tt>{calendar}</tt>";
        calendar = {
          mode = "month";
          weeks-pos = "";
          format = {
            months = "<span color='#${p.blue}'><b>{}</b></span>";
            weekdays = "<span color='#${p.comment}'>{}</span>";
            today = "<span color='#${p.bg}' background='#${p.blue}'><b>{}</b></span>";
          };
        };
      };

      # Only when an app has a tray icon (e.g. Steam closed with Mod+Q).
      tray = {
        icon-size = 14;
        spacing = 8;
        show-passive-items = false;
      };

      # CPU and RAM: the icon only, dim. It lights up yellow above 70% and
      # red above 90%; the numbers are in the tooltip, htop on click.
      cpu = {
        format = "󰻠";
        interval = 3;
        states = {
          warning = 70;
          critical = 90;
        };
        on-click = "kitty -e htop";
      };

      memory = {
        format = "󰍛";
        interval = 5;
        states = {
          warning = 70;
          critical = 90;
        };
        tooltip-format = "{used:0.1f} / {total:0.1f} GiB ({percentage}%)";
        on-click = "kitty -e htop";
      };

      "custom/clipboard" = {
        format = "󰅇";
        tooltip-format = "Clipboard history";
        on-click = "clipboard.sh";
      };

      # Click: wifi menu (networkmanager_dmenu). Middle: password and QR.
      # The network name is in the tooltip.
      network = {
        format-wifi = "{icon}";
        format-ethernet = "󰈀";
        format-disconnected = "󰤮";
        format-icons = [ "󰤟" "󰤢" "󰤥" "󰤨" ];
        tooltip-format-wifi = "{essid} ({signalStrength}%)\n{ipaddr}";
        tooltip-format-ethernet = "{ifname}\n{ipaddr}";
        tooltip-format-disconnected = "No network";
        on-click = "networkmanager_dmenu";
        on-click-middle = "wifi-qr";
      };

      bluetooth = {
        format = "󰂯";
        format-off = "󰂲";
        format-disabled = "󰂲";
        format-connected = "󰂱";
        tooltip-format-connected = "{device_enumerate}";
        tooltip-format-enumerate-connected = "{device_alias}";
        on-click = "bzmenu --launcher rofi";
      };

      pulseaudio = {
        format = "<big>{icon}</big> {volume}%";
        format-muted = "<big>󰝟</big>";
        format-icons.default = [ "󰕿" "󰖀" "󰕾" ];
        scroll-step = 5;
        on-click = "pavucontrol";
        on-click-right = "swayosd-client --output-volume mute-toggle";
        tooltip-format = "{desc}";
      };

      battery = {
        format = "<big>{icon}</big> {capacity}%";
        format-charging = "<big>󰂄</big> {capacity}%";
        format-plugged = "<big>󰚥</big> {capacity}%";
        format-icons = [ "󰁺" "󰁻" "󰁼" "󰁽" "󰁾" "󰁿" "󰂀" "󰂁" "󰂂" "󰁹" ];
        states = {
          warning = 20;
          critical = 10;
        };
        tooltip-format = "{timeTo}";
      };

      "custom/power" = {
        format = "⏻";
        tooltip-format = "Shut down, reboot, log out…";
        on-click = "powermenu.sh";
      };
    };

    # Grey-blue text on a dark background; blue for what is active or gets
    # clicked first, yellow and red only for the states that ask for
    # attention.
    style = ''
      * {
        font-family: "Monaspace Argon", "Symbols Nerd Font";
        font-size: 12px;
        min-height: 0;
        border: none;
        border-radius: 0;
        box-shadow: none;
        text-shadow: none;
      }

      /* Like a kitty window: same background and same text as the terminal
         theme (Tokyo Night Storm, dotfiles/kitty/theme.conf), same
         transparency (0.80 in dotfiles/mango/rules.conf) with the blur
         behind, border and radius of the unfocused windows. */
      window#waybar {
        background: alpha(#${p.bg}, 0.80);
        color: #${p.fgDark};
        border: 1px solid #${p.terminalBlack};
        border-radius: 8px;
      }

      tooltip {
        background: #${p.bgDark};
        border: 1px solid #${p.fgGutter};
        border-radius: 8px;
      }
      tooltip label {
        color: #${p.fg};
      }

      .modules-left {
        padding-left: 4px;
      }
      .modules-right {
        padding-right: 4px;
      }

      #custom-launcher {
        padding: 0 12px 0 10px;
        color: #${p.blue};
      }

      /* The tags: numbers, the active one in a filled box. Narrow: without
         min-width the GTK theme gives every button at least 16px of
         content, and ten tags took up almost twice as much. */
      #workspaces {
        margin-right: 8px;
      }
      #workspaces button {
        min-width: 0;
        margin: 4px 1px;
        padding: 0 6px;
        border-radius: 4px;
        background: transparent;
        color: #${p.fgDark};
        transition: background-color 150ms ease, color 150ms ease;
      }
      #workspaces button.empty {
        color: #${p.dark3};
      }
      #workspaces button:hover {
        background: #${p.bgHighlight};
        color: #${p.fg};
      }
      #workspaces button.active {
        background: #${p.blue};
        color: #${p.bg};
        font-weight: bold;
      }
      #workspaces button.urgent {
        background: #${p.red};
        color: #${p.bg};
      }
      #workspaces button.overview {
        padding: 0 12px;
        background: #${p.magenta};
        color: #${p.bg};
        font-weight: bold;
        letter-spacing: 1px;
      }

      #window {
        padding: 0 8px;
      }

      #clock {
        color: #${p.dark5};
        letter-spacing: 1px;
      }

      #tray,
      #cpu,
      #memory,
      #custom-clipboard,
      #network,
      #bluetooth,
      #pulseaudio,
      #battery,
      #custom-power {
        padding: 0 9px;
      }
      #tray > .passive {
        -gtk-icon-effect: dim;
      }

      /* Where there is only an icon, a little larger than the text; volume
         and battery do the same with <big> in their format. */
      #cpu,
      #memory,
      #custom-clipboard,
      #network,
      #bluetooth,
      #custom-power {
        font-size: 14px;
      }

      /* CPU and RAM stay dim as long as the load is normal. */
      #cpu,
      #memory {
        color: #${p.dark3};
      }
      #cpu.warning,
      #memory.warning {
        color: #${p.yellow};
      }
      #cpu.critical,
      #memory.critical {
        color: #${p.red};
      }

      #network.disconnected,
      #bluetooth.off,
      #bluetooth.disabled,
      #pulseaudio.muted {
        color: #${p.comment};
      }
      #bluetooth.connected {
        color: #${p.blue};
      }

      #battery.charging,
      #battery.plugged {
        color: #${p.green1};
      }
      #battery.warning:not(.charging) {
        color: #${p.yellow};
      }
      #battery.critical:not(.charging) {
        color: #${p.red};
      }

      #custom-power {
        color: #${p.blue};
      }
    '';
  };
}
