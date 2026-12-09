{ config, lib, pkgs, ... }:

let
  p = import ./palette.nix;
  rgb = name: "rgb(${p.${name}})";
  font = "Monaspace Argon";

  # hyprlock logs to a file: idle.py looks there for the compositor's
  # confirmation ("onLockLocked called") before turning the screen off or
  # letting the system sleep. A file and not a pipe: if the reader goes
  # away, hyprlock must not die of SIGPIPE with the screen locked.
  hyprlockLogged = pkgs.writeShellScript "hyprlock-logged" ''
    exec ${lib.getExe config.programs.hyprlock.package} > "$XDG_RUNTIME_DIR/hyprlock.log" 2>&1
  '';

  idle = pkgs.writeShellApplication {
    name = "idle";
    runtimeInputs = [ pkgs.python3 pkgs.swayidle pkgs.systemd pkgs.wlopm ];
    text = ''
      exec ${pkgs.python3}/bin/python ${./idle.py} "$@"
    '';
  };
in
{
  # ══ hyprlock: the lock screen (Mod+L, idle, before sleep) ════════════
  # The password goes through the "hyprlock" PAM stack (hosts/common.nix).
  programs.hyprlock = {
    enable = true;
    settings = {
      general = {
        hide_cursor = true;
        ignore_empty_input = true;
      };
      # The screen as it was, blurred and darkened.
      background = [{
        monitor = "";
        path = "screenshot";
        blur_passes = 3;
        blur_size = 7;
        brightness = 0.6;
        color = rgb "bgDarker";
      }];
      label = [
        {
          monitor = "";
          text = "$TIME";
          font_family = font;
          font_size = 72;
          color = rgb "fg";
          position = "0, 140";
          halign = "center";
          valign = "center";
        }
        {
          monitor = "";
          text = ''cmd[update:60000] date +"%A %d %B"'';
          font_family = font;
          font_size = 16;
          color = rgb "fgDark";
          position = "0, 60";
          halign = "center";
          valign = "center";
        }
      ];
      input-field = [{
        monitor = "";
        size = "300, 48";
        position = "0, -40";
        halign = "center";
        valign = "center";
        rounding = 10;
        outline_thickness = 2;
        outer_color = rgb "blue";
        inner_color = rgb "bg";
        font_color = rgb "fg";
        font_family = font;
        check_color = rgb "yellow";
        fail_color = rgb "red";
        capslock_color = rgb "orange";
        fade_on_empty = false;
        placeholder_text = "<i>password</i>";
        fail_text = "<i>$FAIL ($ATTEMPTS)</i>";
      }];
    };
  };

  # hyprlock runs as its own service, not as a child of the idle service:
  # restarting or updating idle cannot kill a locked screen. idle.py starts
  # it (Mod+L goes through `loginctl lock-session` → swayidle → idle.py).
  systemd.user.services.hyprlock = {
    Unit = {
      Description = "hyprlock, locked screen";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      # A rebuild while it is locked must not unlock.
      X-RestartIfChanged = false;
      StartLimitBurst = 5;
      StartLimitIntervalSec = 30;
    };
    Service = {
      ExecStart = "${hyprlockLogged}";
      # If hyprlock crashes, a new one takes the lock back (the screen stays
      # locked in the meantime: that is the ext-session-lock protocol).
      Restart = "on-failure";
      RestartSec = 1;
    };
  };

  # Different delays on AC and on battery (idle.py): lock, screen off and,
  # on battery only, suspend. A single swayidle, re-armed when the power
  # source changes. It respects inhibitors (video, CLI jobs).
  systemd.user.services.idle = {
    Unit = {
      Description = "Idle: lock, screen off and suspend (AC / battery)";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${idle}/bin/idle";
      Restart = "on-failure";
      RestartSec = 5;
      TimeoutStopSec = 10;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # A gamepad never reaches the compositor: games read it straight from
  # /dev/input, so playing with the controller alone looked like an idle
  # session and the lock came up mid-game, every 15 minutes. wljoywake
  # watches the joysticks (the devices udev tags ID_INPUT_JOYSTICK,
  # hotplug and Steam's virtual pads included) and holds a Wayland idle
  # inhibitor for 30 seconds after every button, D-pad, trigger or stick
  # pushed past half-way. A stick drifting around its centre and the
  # motion sensors do not count: put the pad down and the delays above
  # start again from zero.
  systemd.user.services.wljoywake = {
    Unit = {
      Description = "Gamepad input counts as activity (idle inhibitor)";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      # stdbuf: it prints the pads it opens ("Adding joystick ...") with
      # printf, and without line buffering they never reach the journal.
      ExecStart = "${pkgs.coreutils}/bin/stdbuf -oL ${lib.getExe pkgs.wljoywake}";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
