{ lib, osConfig, ... }:

let
  p = import ./palette.nix;
  inherit (osConfig.host) laptop;
in
{
  # ══ waybar: la barra (Ctrl+Alt+W la nasconde) ═══════════════════════
  # Una striscia sola con un bordo sottile, staccata dai bordi dello
  # schermo, fatta come una finestra del terminale: stessi colori (Tokyo
  # Night Storm), stessa trasparenza. Un solo colore d'accento, il blu.
  #   sinistra  il fiocco (click: launcher), i tag 1–9 e 0 come numeri
  #             (quello attivo in un riquadro pieno, quelli vuoti spenti)
  #             e il titolo della finestra a fuoco
  #   centro    giorno, data e ora
  #   destra    tray, CPU e RAM (icone spente, che si accendono sopra
  #             soglia), appunti, rete, bluetooth, volume, batteria
  #             (portatile), spegnimento
  # Niente icone delle app: provate (a colori e come glifi), non
  # convincevano. I tag e il titolo vengono dai moduli di waybar per
  # mango, che parlano con il suo IPC (MANGO_INSTANCE_SIGNATURE, importata
  # nella sessione da mango-session-start).
  programs.waybar = {
    enable = true;
    systemd.enable = true;   # parte con graphical-session.target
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
        tooltip-format = "Avvia un'app";
        on-click = "rofi -show drun";
      };

      # I tag come numeri, il decimo è lo 0 (Mod+0). Nell'overview mango
      # ha un tag solo e il modulo mostra un bottone soltanto.
      "mango/workspaces" = {
        format = "{icon}";
        format-icons = lib.genAttrs (map toString (lib.range 1 9)) lib.id // {
          "10" = "0";
        };
        overview-label = "OVERVIEW";
        on-click = "activate";
      };

      # Il titolo della finestra a fuoco, senza icona.
      "mango/window" = {
        format = "{title}";
        max-length = 40;
      };

      # "Sunday 29 November  23:41"; il calendario nel tooltip.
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

      # Solo quando un'app ha un'icona nel tray (es. Steam chiuso con Mod+Q).
      tray = {
        icon-size = 14;
        spacing = 8;
        show-passive-items = false;
      };

      # CPU e RAM: solo l'icona, spenta. Si accende di giallo sopra il 70%
      # e di rosso sopra il 90%; i numeri sono nel tooltip, htop al click.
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
        tooltip-format = "Cronologia appunti";
        on-click = "clipboard.sh";
      };

      # Click: menu wifi (networkmanager_dmenu). Medio: password e QR.
      # Il nome della rete è nel tooltip.
      network = {
        format-wifi = "{icon}";
        format-ethernet = "󰈀";
        format-disconnected = "󰤮";
        format-icons = [ "󰤟" "󰤢" "󰤥" "󰤨" ];
        tooltip-format-wifi = "{essid} ({signalStrength}%)\n{ipaddr}";
        tooltip-format-ethernet = "{ifname}\n{ipaddr}";
        tooltip-format-disconnected = "Nessuna rete";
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
        tooltip-format = "Spegni, riavvia, esci…";
        on-click = "powermenu.sh";
      };
    };

    # Testo grigio-azzurro su fondo scuro; il blu per ciò che è attivo o si
    # clicca per primo, giallo e rosso solo per gli stati che chiedono
    # attenzione.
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

      /* Come una finestra di kitty: stesso fondo e stesso testo del tema
         del terminale (Tokyo Night Storm, dotfiles/kitty/theme.conf),
         stessa trasparenza (0.80 in dotfiles/mango/rules.conf) con il blur
         dietro, bordo e raggio delle finestre non a fuoco. */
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

      /* I tag: numeri, quello attivo in un riquadro pieno. Stretti: senza
         min-width il tema GTK dà a ogni bottone almeno 16px di contenuto,
         e dieci tag occupavano quasi il doppio. */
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

      /* Dove c'è solo un'icona, un po' più grande del testo; volume e
         batteria fanno lo stesso con <big> nel loro format. */
      #cpu,
      #memory,
      #custom-clipboard,
      #network,
      #bluetooth,
      #custom-power {
        font-size: 14px;
      }

      /* CPU e RAM stanno spente finché il carico è normale. */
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
