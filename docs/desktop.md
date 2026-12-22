# The desktop

How the desktop is put together and how each part behaves. For the list of
keys see the [README](../README.md#keybindings).

- [The pieces](#the-pieces)
- [How the session starts](#how-the-session-starts)
- [The mango config](#the-mango-config)
- [Layout: a scrolling strip on every tag](#layout-a-scrolling-strip-on-every-tag)
- [The carousel overview](#the-carousel-overview)
- [Scripts behind the keys](#scripts-behind-the-keys)
- [Game mode](#game-mode)
- [Bar and control centre](#bar-and-control-centre)
- [Lock and power saving](#lock-and-power-saving)
- [Clipboard and night light](#clipboard-and-night-light)
- [Privacy while sharing the screen](#privacy-while-sharing-the-screen)
- [Touchpad, keyboard and volume](#touchpad-keyboard-and-volume)
- [Monitors and per-host options](#monitors-and-per-host-options)
- [mango on NVIDIA](#mango-on-nvidia)
- [Fonts](#fonts)
- [Preview in a VM](#preview-in-a-vm)
- [History](#history)

## The pieces

The compositor is [mango](https://mangowm.github.io) (wlroots, with a
scrolling layout like niri). Instead of an all-in-one shell there are small
programs, each in its own module and all coloured from `home/palette.nix`:

| What | Program | Module |
|------|---------|--------|
| Bar | waybar | `home/waybar.nix` |
| Launcher and menus | rofi, networkmanager_dmenu, bzmenu | `home/rofi.nix` |
| Notifications and control centre | swaync | `home/notifications.nix` |
| Volume and brightness OSD | swayosd | `home/notifications.nix` |
| Lock and idle | hyprlock, swayidle + `idle.py`, wljoywake | `home/lock.nix` |
| Wallpaper | awww + `wallpaper.sh` | `home/session.nix`, `home/mango.nix` |
| Clipboard | cliphist + wl-clip-persist | `home/session.nix` |
| Night light | wl-gammarelay-rs | `home/session.nix` |
| Admin password prompt, disks, battery | polkit-gnome, udiskie, batsignal | `home/session.nix` |

## How the session starts

SDDM starts `mango-session`, a wrapper defined in `hosts/common.nix`, which
starts mango. The config's `exec_once`, `mango-session-start`, passes mango's
environment to systemd and dbus and starts `mango-session.target`, which
pulls in `graphical-session.target`. Every program in the table above is a
user service tied to that target. When mango exits, the wrapper stops the
target and the services with it.

To see what did not start:

```sh
systemctl --user list-units --failed
journalctl --user -b -u waybar -u swaync -u idle -u hyprlock
```

## The mango config

It lives in `dotfiles/mango/`:

| File | Content |
|------|---------|
| `config.conf` | options; one file for every machine |
| `binds.conf` | keys |
| `rules.conf` | rules for windows and layers: opacity, floating, privacy |
| `gaming.conf` | includes `config.conf`, then removes gaps, animations, blur and shadows |
| `theme.conf` | colours and cursor, **generated** by `home/mango-configs.nix` |
| `host.conf` | keyboard layout and the host's own lines, **generated** |

At build time every file goes through `mango -p`. An error, or even a
warning (unknown option or command, duplicate bind, missing include), stops
the build. `~/.config/mango` is read-only in the store: edit the repository,
rebuild, then `Mod+Shift+C` reloads the config without logging out.

mango splits bind arguments on commas, so commands contain none: anything
complex is in a script. A `#: ...` line above a bind puts it in the
cheatsheet (`Mod+Shift+/`). `nix flake check` verifies that every `#:` has
its bind and that `Mod+Shift+T` and `Mod+Shift+R` stay free.

## Layout: a scrolling strip on every tag

As in niri, windows sit side by side and the screen scrolls over them. New
windows open at half width. `Mod+R` cycles 1/3, 1/2, 2/3 and full,
`Mod+Shift+←/→` resizes, `Mod+.` and `Mod+,` stack the window into the
neighbouring column (up and down move within the stack). There are 10 tags
(`Mod+1`…`0`), all visible in the bar; pressing the current tag again
returns to the previous one. `Mod+G` joins the window to the one on its
right as a tabbed group.

**A window alone in a tag** takes the full width, and while it is alone
`Mod+R` and resizing do nothing. That is how mango behaves with
`scroller_ignore_proportion_single=0`. As soon as a second window arrives,
the normal widths return. The alternatives, in `config.conf`:
`scroller_ignore_proportion_single=1` (a lone window opens at half width,
centred, and can be resized), or a `scroller_proportion_single:0.6` rule in
`rules.conf` to make certain apps open narrower when alone.

## The carousel overview

`Mod+S`, or a four-finger swipe, opens the overview: the windows of every
tag in one row, the focused one large in the centre and the others smaller
towards the sides. `←`/`→` (with or without `Mod`) or a three-finger swipe
turn it. `Enter`, `Esc`, a left click or `Mod+S` again go to the chosen
window in its tag; a right click closes it.

mango does not have this. It is a local patch for mango 0.19,
`patches/mango-overview-carousel.patch` (option `ov_carousel=1`), applied by
`mangoOverlay` in `flake.nix` to the systems, the checks and the preview.
The windows in the overview are scaled-down previews, not resized windows,
so their content does not reflow.

Because of the patch mango is compiled locally (about a minute) instead of
coming from the cache. If a nixpkgs update breaks the patch, the mango build
fails and `nix flake check` says so before any rebuild. Then either adapt
the patch, or go back to plain mango by removing the overlay and
`ov_carousel` from `config.conf` (without the patch `mango -p` rejects it as
an unknown option).

## Scripts behind the keys

They are in `dotfiles/mango/scripts/`. `home/mango-scripts.nix` installs each
as a command of the same name, with its dependencies, after ShellCheck.

| Script | Keys | What it does |
|--------|------|--------------|
| `dontkillsteam.sh` | `Mod+Q`, `Alt+F4` | closes the window; Steam goes to the tray instead |
| `windowpin.sh` | `Mod+Shift+F` | floating, centred, on every tag (and back) |
| `keyboardswitch.sh` | `Mod+K` | next layout, with a notification |
| `gamemode.sh` | `Mod+Alt+G` | game mode, see below |
| `filesearch.sh` | `Mod+Shift+E` | files and folders of your home (fd) in rofi, opened with the right app |
| `screenshot.sh` | `Mod+P`, `Mod+Ctrl+P`, `Mod+Alt+P`, `Print` | region, region + swappy, screen |
| `wallpaper.sh` | `Mod+Alt+←/→`, `Mod+Shift+W` | previous/next wallpaper, picker with previews |
| `powermenu.sh` | `Mod+Backspace`, ⏻ in the bar | lock, log out, suspend, reboot, shut down |
| `clipboard.sh` | `Mod+V`, clipboard box in the bar | history; `Shift+Del` removes an entry |
| `cheatsheet.sh` | `Mod+Shift+/` | every key, read from `binds.conf` |
| `nightlight.sh` | moon button | night light on/off from the control centre |

Screenshots go to `~/Pictures/Screenshots` and to the clipboard. Wallpapers
are read from `~/Pictures/Wallpapers` (png, jpg, webp, gif). At login the
`wallpaper` service restores the last one chosen, or SDDM's `bg.png` the
first time.

**Adding a script:** put the file in the folder and add a line to
`home/mango-scripts.nix`. The `mango-scripts` check fails if a script is not
packaged, or if a bind, the bar or swaync call one that does not exist, and
it runs every script against fake versions of mango, rofi and friends.

## Game mode

`Mod+Alt+G` makes mango load `gaming.conf` with
`mmsg dispatch load_config_file`; pressing again returns to `config.conf`.
No files are copied: the two configs are validated together and cannot
drift apart.

The state is in `$XDG_RUNTIME_DIR/mango-gamemode/`, separate for each mango
instance, so a new login starts from the normal config. A lock queues two
quick presses. If mango refuses the change the state stays as it was, and
the script never hands mango a file that does not exist (mango would fall
back to its defaults, with no keys at all). `Mod+Shift+C` reloads whichever
config is active.

This is separate from Feral GameMode (`gamemoderun %command%` in Steam's
launch options), which sets the CPU governor and process priorities while a
game runs. The two add up.

## Bar and control centre

The bar is a single strip with a thin border, detached from the screen
edges and styled like a kitty window: same background and text as the
terminal theme, 80 % opacity with mango's blur behind. Blue is the only
accent colour.

- **Left:** the NixOS snowflake (click: launcher), the tags 1–9 and 0 as
  narrow numbers (the active one in a blue box, those with windows bright,
  empty ones dim; click to go there), and the title of the focused window.
- **Centre:** day, date and time, with a calendar in the tooltip.
- **Right:** tray, CPU and RAM (icon only: yellow above 70 %, red above
  90 %, numbers in the tooltip, click for htop), clipboard, Wi-Fi (click:
  Wi-Fi menu, middle click: Wi-Fi QR), Bluetooth (click: menu), volume
  (click: pavucontrol, right click: mute, wheel: ±5 %), battery on laptops,
  power.

In the overview the tags are replaced by a single `OVERVIEW` box.
`Ctrl+Alt+W` hides the bar. Tags and title come from waybar's mango modules
(`mango/workspaces`, `mango/window`).

The control centre (`Mod+N` or `Mod+Shift+P`) has do-not-disturb, buttons
for Wi-Fi, Bluetooth, Wi-Fi QR, night light and power, volume, brightness
on laptops, the media player and the notifications. `Mod+Ctrl+N` toggles
do-not-disturb, `Mod+Shift+N` hides the popups.

**Wi-Fi QR.** For the credentials and a QR code of the current network:
search **Wi-Fi QR** in rofi, middle-click the Wi-Fi icon, use the button in
the control centre, or "show password" in the Wi-Fi menu. A kitty window
opens with `nmcli`. No file with the password is created and nothing is
copied to the clipboard. Close it when you are done.

## Lock and power saving

The locker is hyprlock (`Mod+L`, or `loginctl lock-session`), running as its
own user service so that restarting other services cannot close it.
`home/idle.py` starts a single `swayidle` with these delays, counted from
the last activity:

| Profile | Lock | Screen off | Suspend |
|---------|------|------------|---------|
| On battery | 5 minutes | 6 minutes | 20 minutes |
| On AC | 15 minutes | 20 minutes | never |

The config is shared: a desktop uses the AC profile. Change the delays in
`home/idle.py` and rebuild.

- UPower is read every 5 seconds. When the power source changes, the timers
  restart from zero and the screens turn back on, without unlocking.
- If UPower does not answer: lock at 5 minutes, screen off at 6, no
  automatic suspend.
- Before turning the screen off or suspending, `idle.py` waits for hyprlock
  to confirm the lock (4 seconds at most). No lock, no suspend.
- A suspend from the menu or the lid also locks first (`before-sleep`).
- Suspend respects logind inhibitors.
- A gamepad counts as activity. mango sees keyboard, mouse and touchpad,
  but games read the controller straight from `/dev/input`: `wljoywake`
  watches the pads (hotplug and Steam's virtual ones included) and holds an
  idle inhibitor for 30 seconds after each button, D-pad, trigger or stick
  pushed past half-way. A stick drifting around its centre does not count.
  Its journal lists the pads it opened (`Adding joystick /dev/input/event…`).

```sh
systemctl --user status idle hyprlock wljoywake
journalctl --user -b -u idle -u hyprlock -u wljoywake
```

**Laptop battery.** UPower (`hosts/common.nix`) feeds both the battery in
the bar and the idle profiles; power-profiles-daemon handles the power
profiles and does not replace it. batsignal warns at 10 % and again at 5 %.
If the battery does not show up:

```sh
systemctl status upower
upower -d
systemctl --user status waybar batsignal
```

If UPower lists no battery, look at `ls /sys/class/power_supply` and
`journalctl -b -u upower`: the problem is upstream of the bar.

## Clipboard and night light

cliphist records text and images (the last 500 entries), and
wl-clip-persist keeps the last copy alive after the app that made it
closes. `wl-copy` and `wl-paste` remain available for Neovim and the
terminal.

`Alt+F8` sets the screen to 4000 K and `Alt+F9` to 6500 K; the moon button
in the control centre does the same. There is no schedule, only manual.

## Privacy while sharing the screen

The Wi-Fi QR window has `shield_when_capture` (`rules.conf`): in a
screencast it is a black rectangle, on your monitor it looks normal.
**Nothing else is hidden**: rofi menus (clipboard history included),
notifications and the control centre appear in the share like everything
else. Before sharing real data, try a preview with a dummy clipboard entry.

## Touchpad, keyboard and volume

**Touchpad** (in `config.conf`, only relevant on laptops): tap to click,
natural scrolling, two- and three-finger click anywhere (`clickfinger`, no
button areas), disabled while typing. Three fingers left/right: the window
next door; up/down: next/previous tag; four fingers up/down: the overview.
No hot corners.

**Keyboard.** The layout comes from the host's
`services.xserver.xkb.layout` and ends up in the generated `host.conf`. If
it is not `us`, mango adds `us` as a second layout and `Mod+K` switches;
SDDM and the console keep only the declared one.

**Volume** is on `Alt+F11`/`Alt+F12` (mute `Alt+F10`), leaving plain F11 and
F12 to applications. Volume, brightness and media keys also work on the
lock screen.

## Monitors and per-host options

`config.conf` is shared. What depends on hardware goes in the host file,
`hosts/<name>/configuration.nix`:

```nix
host.mango.extraConfig = ''
  monitor_rule=name:^DP-1$,width:2560,height:1440,refresh:144,x:0,y:0,scale:1,vrr:1
'';
```

- These lines end up in `host.conf`, which `config.conf` includes last. For
  an option also set in the shared config the host wins (and in game mode,
  `gaming.conf` wins for gaps, animations and blur).
- They go through `mango -p` like everything else: a wrong key stops the
  build.
- `width`, `height` and `refresh` must be given together. mango picks the
  mode with that resolution closest to the refresh you write.
- Without a rule mango uses the monitor's preferred mode.
- Output names and modes: `mmsg get all-monitors` under mango.
- `vrr:1` is safe to ask for: mango tests it and stays without if the
  driver refuses.

The desktop declares its ASUS VG279 on `DP-1`: 1920x1080 at 144 Hz (that
monitor's preferred mode is 60 Hz), scale 1, VRR off because the driver
does not currently offer it on that output.

## mango on NVIDIA

Settings in `hosts/armoredcoreVIF/configuration.nix`:

- **VRAM.** The driver does not return to the pool the VRAM freed by
  Wayland compositors. It ships a corrective profile for Hyprland, kwin,
  mutter and others, but not for mango, so the host adds one for the
  `mango` process. With `nvtop`, mango should sit around 100 MiB rather
  than near 1 GiB.
- **Suspend.** `hardware.nvidia.powerManagement.enable` saves the VRAM
  before sleep, so windows do not come back black.
- **Environment.** `GBM_BACKEND` and `__GLX_VENDOR_LIBRARY_NAME` are not
  set: recent drivers do not need them.
- **Cursor.** If it disappears or leaves trails, add
  `WLR_NO_HARDWARE_CURSORS = "1"` to the host's `sessionVariables`.

## Fonts

The family is **Monaspace Argon** for GTK, Qt, the bar, menus,
notifications, the lock screen and SDDM. Kitty uses its PostScript name,
`MonaspaceArgon-Regular`, at size 9.

| Set in | What |
|--------|------|
| `hosts/common.nix` | fontconfig defaults for sans-serif and monospace, SDDM |
| `home/desktop.nix` | GTK and Qt5/Qt6 at 10 pt, kitty |
| `home/waybar.nix`, `home/rofi.nix`, `home/notifications.nix`, `home/lock.nix`, `home/mango-configs.nix` | bar, menus, notifications, lock, mango's group tabs |

Qt is handled by home-manager through qt5ct/qt6ct. Their two INI files are
read-only, so change fonts in `home/desktop.nix`, not in their GUIs. After
a rebuild log out and back in. To verify:

```sh
fc-match sans-serif
fc-match monospace
```

Noto, emoji and symbol fonts remain as fallbacks.

## Preview in a VM

```sh
nix build .#desktop-preview && ls result/*.png
```

This boots a NixOS VM with mango and the laptop's real configs, opens one
and two windows, rofi, the control centre and hyprlock (unlocked with the
password), saves screenshots, and fails if waybar, swaync or hyprlock
report errors. It takes a few minutes and needs KVM, which is why it is not
among the checks. A VM has no real GPU: blur, screen capture and hyprlock's
background still have to be tried on hardware.

## History

Earlier desktops are in the git history: DankMaterialShell up to commit
`66176da`, niri with Noctalia up to `a3983cc`.
