# Preview of the desktop in a VM: the real mango, with the configs that
# home-manager generates for the laptop, plus waybar, rofi, swaync and
# hyprlock. It is not in `checks` (it takes a few minutes and nixup runs
# the checks at every update): run it by hand and it leaves the
# screenshots in result/.
#
#   nix build .#desktop-preview && ls result/*.png
#
# It also verifies that the programs start without config errors: waybar
# and swaync have no offline check, here they really run.
{ pkgs, home, wallpaper }:

let
  file = name: home.xdg.configFile.${name}.source;
  # The same ~/.config folder the user would have, only the graphical pieces.
  configHome = pkgs.linkFarm "preview-config" {
    "mango" = file "mango";
    "waybar/config" = file "waybar/config";
    "waybar/style.css" = file "waybar/style.css";
    "swaync/config.json" = file "swaync/config.json";
    "swaync/style.css" = file "swaync/style.css";
    "hypr/hyprlock.conf" = file "hypr/hyprlock.conf";
    "rofi/config.rasi" = home.home.file."${home.home.homeDirectory}/.config/rofi/config.rasi".source;
    "gtk-3.0/settings.ini" = file "gtk-3.0/settings.ini";
  };

  # In place of mango-session-start (which would start the real user
  # services): launch the pieces to look at directly and save mango's
  # environment for the test's commands.
  sessionStart = pkgs.writeShellScriptBin "mango-session-start" ''
    export -p > /tmp/mango-env
    awww-daemon > /tmp/awww.log 2>&1 &
    waybar > /tmp/waybar.log 2>&1 &
    swaync > /tmp/swaync.log 2>&1 &
    sleep 2
    awww img --transition-type none ${wallpaper}
  '';
in
pkgs.testers.runNixOSTest {
  name = "desktop-preview";

  nodes.machine = { pkgs, ... }: {
    virtualisation = {
      memorySize = 3072;
      cores = 4;
    };
    boot.kernelParams = [ "video=1920x1080" ];
    hardware.graphics.enable = true;
    programs.mango.enable = true;
    security.pam.services.hyprlock = { };
    services.pipewire = { enable = true; pulse.enable = true; };
    networking.networkmanager.enable = true;

    fonts.packages = [ pkgs.monaspace pkgs.nerd-fonts.symbols-only pkgs.noto-fonts ];
    fonts.fontconfig.defaultFonts = {
      sansSerif = [ "Monaspace Argon" ];
      monospace = [ "Monaspace Argon" "Symbols Nerd Font Mono" ];
    };

    users.users.dokkan = {
      isNormalUser = true;
      password = "anteprima";
    };
    services.getty.autologinUser = "dokkan";
    environment.systemPackages = [
      sessionStart
      pkgs.waybar pkgs.rofi pkgs.swaynotificationcenter pkgs.hyprlock
      pkgs.awww pkgs.kitty pkgs.libnotify
      home.gtk.iconTheme.package pkgs.hicolor-icon-theme
    ];
    environment.variables = {
      XDG_CONFIG_HOME = "${configHome}";
      # The VM has no real GPU: Mesa renders in software.
      WLR_RENDERER_ALLOW_SOFTWARE = "1";
    };
    # Automatic login on tty1 → mango with the real config.
    programs.bash.loginShellInit = ''
      if [ "$(tty)" = /dev/tty1 ]; then
        exec mango -c ${configHome}/mango/config.conf > /tmp/mango.log 2>&1
      fi
    '';
  };

  testScript = ''
    import json
    import shlex

    def user(command):
        return machine.succeed("su dokkan -c " + shlex.quote(". /tmp/mango-env; " + command))

    def clients():
        return json.loads(user("mmsg get all-clients"))

    def logs():
        print(machine.execute("tail -n 40 /tmp/mango.log /tmp/waybar.log /tmp/swaync.log /tmp/awww.log")[1])

    machine.wait_for_unit("multi-user.target")
    machine.wait_for_file("/tmp/mango-env", timeout=120)
    # nixpkgs wraps them: the process name is .waybar-wrapped.
    try:
        machine.wait_until_succeeds("pgrep -x .waybar-wrapped && pgrep -x .swaync-wrapped", timeout=60)
    except Exception:
        logs()
        machine.screenshot("0-error")
        raise
    machine.sleep(5)
    logs()

    # No config or CSS errors in the programs that were started. mango's
    # log also contains Xwayland (noisy without a GPU): for mango only
    # wlroots' [ERROR] lines count.
    machine.succeed("! grep -F '[ERROR]' /tmp/mango.log")
    machine.succeed("! grep -iE 'error|warning' /tmp/waybar.log | grep -vE 'no bluetooth|No batteries|portal'")
    machine.succeed("! grep -iE 'error|critical|warning' /tmp/swaync.log | grep -vE 'portal|backlight'")
    machine.screenshot("1-desktop")

    # Two windows: the first takes the full width, then they sit side by side.
    user("kitty >/dev/null 2>&1 &")
    machine.sleep(4)
    machine.screenshot("2-one-window")
    user("kitty >/dev/null 2>&1 &")
    machine.sleep(4)
    machine.screenshot("3-two-windows")
    print(json.dumps(clients(), indent=1))

    user("rofi -show drun >/dev/null 2>&1 &")
    machine.sleep(3)
    machine.screenshot("4-rofi")
    machine.send_key("esc")
    machine.sleep(1)

    user("notify-send -a test 'Test notification' 'Tokyo Night Storm' || true")
    user("swaync-client -op -sw")
    machine.sleep(3)
    machine.screenshot("5-control-centre")
    user("swaync-client -cp -sw")
    machine.sleep(1)

    # Overview (Mod+S): four windows on three tags.
    user("mmsg dispatch view,2")
    user("kitty -e top >/dev/null 2>&1 &")
    machine.sleep(3)
    user("mmsg dispatch view,3")
    user("kitty >/dev/null 2>&1 &")
    machine.sleep(3)
    user("mmsg dispatch view,1")
    machine.sleep(1)

    # The carousel (ov_carousel, from the patch): one row centred
    # vertically, the focused window large in the middle of the screen.
    def monitor():
        return json.loads(user("mmsg get all-monitors"))["monitors"][0]

    def carousel():
        m = monitor()
        cs = clients()["clients"]
        assert len(cs) == 4, cs
        mids = {round(c["y"] + c["height"] / 2) for c in cs}
        assert max(mids) - min(mids) <= 2, cs
        f = [c for c in cs if c["id"] == m["active_client"]["id"]][0]
        assert abs(f["x"] + f["width"] / 2 - (m["x"] + m["width"] / 2)) <= 2, (m, f)
        assert all(c["height"] < f["height"] for c in cs if c is not f), cs
        # All inside the screen, without overlapping.
        row = sorted(cs, key=lambda c: c["x"])
        assert row[0]["x"] >= m["x"] and row[-1]["x"] + row[-1]["width"] <= m["x"] + m["width"], row
        assert all(a["x"] + a["width"] < b["x"] for a, b in zip(row, row[1:])), row
        return f["id"]

    user("mmsg dispatch toggleoverview")
    machine.sleep(2)
    machine.screenshot("7-overview")
    first = carousel()
    # Mod+→ (focusdir) and the arrow alone turn the ring...
    user("mmsg dispatch focusdir,right")
    machine.sleep(2)
    machine.screenshot("7b-overview-turned")
    second = carousel()
    assert second != first
    machine.send_key("right")
    machine.sleep(2)
    assert carousel() not in (first, second)
    machine.send_key("left")
    machine.sleep(2)
    assert carousel() == second
    # ...and Enter closes on the window in the centre, in its tag.
    machine.send_key("ret")
    machine.sleep(2)
    machine.screenshot("8-after-overview")
    assert monitor()["active_client"]["id"] == second
    cs = clients()["clients"]
    chosen = [c for c in cs if c["id"] == second][0]
    assert chosen["is_visible"], cs
    assert all(not c["is_visible"] for c in cs if c["tags"] != chosen["tags"]), cs
    # Afterwards no client may still have the overview geometry.
    user("mmsg dispatch view,1")
    machine.sleep(2)
    tag1 = [c for c in clients()["clients"] if 1 in c["tags"]]
    assert len(tag1) == 2 and all(c["width"] > 500 for c in tag1), tag1

    # hyprlock: it locks, then the real password (PAM) unlocks.
    user("hyprlock > /tmp/hyprlock.log 2>&1 &")
    machine.wait_until_succeeds("grep -q 'onLockLocked called' /tmp/hyprlock.log", timeout=30)
    machine.sleep(3)
    machine.screenshot("6-lock")
    machine.send_chars("anteprima\n")
    machine.wait_until_fails("pgrep -x hyprlock", timeout=30)
    machine.succeed("! grep -iE 'config error' /tmp/hyprlock.log")
  '';
}
