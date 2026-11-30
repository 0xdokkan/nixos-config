# nixos-config

My NixOS desktop as a flake: the [mango](https://mangowm.github.io) scrolling
Wayland compositor with waybar, rofi and swaync, in Tokyo Night Storm. Two
machines share one configuration. Everything lives in this repository, is
checked at build time, and can be rolled back from the boot menu.

- [What you get](#what-you-get)
- [Repository layout](#repository-layout)
- [Try it without installing](#try-it-without-installing)
- [Use it on your machine](#use-it-on-your-machine)
- [Daily use](#daily-use)
- [Keybindings](#keybindings)
- [Customising](#customising)
- [The two hosts](#the-two-hosts)
- [Not on NixOS?](#not-on-nixos)
- [More documentation](#more-documentation)

## What you get

| Part | Choice | Where |
|------|--------|-------|
| Compositor | mango 0.18: windows side by side on a scrolling strip, 10 tags, a carousel overview | `dotfiles/mango/`, `patches/` |
| Login screen | SDDM with the sddm-astronaut theme | `hosts/common.nix` |
| Bar | waybar | `home/waybar.nix` |
| Launcher and menus | rofi: apps, Wi-Fi, Bluetooth, clipboard, power, wallpaper, file search | `home/rofi.nix` |
| Notifications | swaync (with a control centre) and swayosd for volume and brightness | `home/notifications.nix` |
| Lock and idle | hyprlock, swayidle with separate battery and AC timings | `home/lock.nix`, `home/idle.py` |
| Wallpaper, clipboard, night light | awww, cliphist, wl-gammarelay-rs | `home/session.nix` |
| Terminal and shell | kitty, zsh with powerlevel10k, eza, zoxide, yazi | `home/desktop.nix`, `home/shell.nix` |
| Editor | Neovim with LazyVim | `home/dev.nix`, `dotfiles/nvim/` |
| Look | one Tokyo Night Storm palette, a matching GTK theme, Monaspace Argon, Bibata cursor | `home/palette.nix`, `home/desktop.nix` |
| System | PipeWire, NetworkManager, Bluetooth (with LibrePods for AirPods), Steam and GameMode, Docker, libvirt, Mullvad, ZeroTier | `hosts/common.nix` |
| Development | per-project dev shells (C, Rust, Zig, Python, Odin, Go), a CTF shell, AI command-line tools | `templates/`, `flake.nix`, `home/dev.nix` |
| Maintenance | `nixup`: update, check, build, show what changes, ask before switching | `home/nixup.sh` |

## Repository layout

```
flake.nix      inputs, the two hosts, checks, dev shells, project templates
hosts/
  common.nix   everything the machines share: desktop, audio, user, services
  options.nix  what a host declares about itself (laptop or not, monitors)
  <name>/      one folder per machine: its differences and its hardware file
home/          the home-manager configuration, one module per component
dotfiles/      plain config files: mango, nvim, kitty, zsh, cava, fastfetch, GTK
patches/       the carousel overview patch for mango
templates/     project templates with a dev shell: c, rust, zig, python, odin, go
tests/         what `nix flake check` runs
docs/          the longer guides
```

## Try it without installing

You need Nix with flakes enabled, on any distribution.

```sh
git clone https://github.com/0xdokkan/nixos-config ~/nixos-config
cd ~/nixos-config

nix flake check                 # evaluate both hosts and run every check
nix build .#desktop-preview     # the real desktop in a VM, screenshots in result/
```

`desktop-preview` needs KVM and takes a few minutes. The VM has no real GPU, so
blur and screen capture do not look like they do on hardware.

For a VM you can click around in (user `dokkan`, password `cambiami`):

```sh
nix build .#nixosConfigurations.armoredcoreVIP.config.system.build.vm
./result/bin/run-armoredcoreVIP-vm
```

## Use it on your machine

This assumes NixOS is already installed on an x86_64 machine that boots with
UEFI. For a machine with nothing on it, follow [docs/install.md](docs/install.md).

**1. Clone into `~/nixos-config`.** The path matters: the Neovim config is a
live link into it and `nixup` looks for the repository there.

```sh
git clone https://github.com/0xdokkan/nixos-config ~/nixos-config
cd ~/nixos-config
```

**2. Create your host.** Start from the one closest to your hardware:
`armoredcoreVIP` is an Intel laptop, `armoredcoreVIF` an NVIDIA desktop.

```sh
cp -r hosts/armoredcoreVIP hosts/myhost
nixos-generate-config --show-hardware-config > hosts/myhost/hardware-configuration.nix
```

In `hosts/myhost/configuration.nix` set `networking.hostName = "myhost";` and
read the rest: the file is short and every block is about my hardware
(keyboard layout, graphics driver, battery thresholds). Then register the
host in `flake.nix`:

```nix
nixosConfigurations = {
  myhost = mkHost "myhost";
  # ...
};
```

**3. Make it yours.** These are the personal bits:

| What | Where | Notes |
|------|-------|-------|
| User name `dokkan` | `flake.nix`, `hosts/common.nix`, `home/default.nix`, `tests/` | `grep -rl dokkan flake.nix hosts home tests \| xargs sed -i 's/dokkan/yourname/g'` |
| SSH key | `dotfiles/ssh/id_ed25519.pub` | **Replace it with your own public key.** sshd is on and accepts only that key, so leaving mine there would let me log in to your machine. Or turn sshd off in `hosts/common.nix`. |
| Password | `initialPassword` in `hosts/common.nix` | `cambiami`, used only when the configuration creates the user. Run `passwd` at first login. |
| Git identity | `home/dev.nix` | name and email |
| Time zone and locale | `hosts/common.nix` | `Europe/Rome`, `en_US.UTF-8` |
| Keyboard layout | `services.xserver.xkb.layout` in your host file | `us` if unset. SDDM, the console and mango all read it. |
| Monitors | `host.mango.extraConfig` in your host file | resolution, refresh rate, scale: see [Customising](#customising) |
| Apps and services | `home/desktop.nix`, `home/dev.nix`, `hosts/common.nix` | remove what you do not use: Steam, Docker, libvirt, Mullvad, ZeroTier, the AI tools |
| Login screen | `sddmTheme` in `hosts/common.nix` | header text, and a 1920x1080 screen is assumed |

**4. Track the new files.** Flakes only see files that git knows about:

```sh
git add -A
```

**5. Switch.**

```sh
sudo nixos-rebuild switch --flake ~/nixos-config#myhost
```

On a stock install flakes are not enabled yet, so the first time add
`--option experimental-features "nix-command flakes"`. Nix also asks whether
to trust the extra binary cache declared in `flake.nix` (it saves compiling
the AI tools): answer yes, or pass `--option accept-flake-config true`.

**6. Reboot** and choose **mango** in SDDM.

The checks in `tests/` evaluate my two hosts. Keep those folders, or point
`vip` and `vif` at the top of `tests/default.nix` to your own hosts.

## Daily use

```sh
sudo nixos-rebuild switch --flake ~/nixos-config#<host>   # apply your edits
nixup            # update every input, check, build, show the diff, ask
nixup ai         # update only the AI tools
nixup apply      # the same steps without looking for updates
sudo nixos-rebuild switch --rollback                       # undo the last switch
```

- **Install a package:** add its name to `home.packages` in `home/desktop.nix`
  (your apps) or to `environment.systemPackages` in `hosts/common.nix`
  (system tools), then rebuild. There is no `pacman -S` or `apt install`.
- **Find a package:** <https://search.nixos.org>, or `nix search nixpkgs name`.
  Typing a command that is not installed tells you which package has it.
- **Try a program once:** `nix shell nixpkgs#cowsay`.
- **Edit a config:** the files under `~/.config` are read-only links into the
  Nix store. Edit the repository and rebuild. After a mango change,
  `Mod+Shift+C` reloads it without logging out.
- **Go back:** every switch is a generation you can pick in the boot menu.
  Generations older than 14 days are deleted once a week.

More in [docs/nix-and-updates.md](docs/nix-and-updates.md).

## Keybindings

`Mod` is the Super key. `Mod+Shift+/` shows the full list on screen.

**Session and windows**

| Keys | Action |
|------|--------|
| `Mod+Q`, `Alt+F4` | Close the window (Steam goes to the tray instead) |
| `Mod+L` | Lock the screen |
| `Mod+Backspace` | Power menu: lock, log out, suspend, reboot, shut down |
| `Mod+Delete` | Quit mango |
| `Mod+Shift+C` | Reload the mango config |
| `Mod+W`, `Mod+Z` | Toggle floating |
| `Mod+Shift+F` | Pin: floating, centred and on every tag |
| `Mod+M` | Maximise, keeping the bar and gaps |
| `Mod+Shift+M`, `Alt+Enter` | Fullscreen |

**Apps and menus**

| Keys | Action |
|------|--------|
| `Mod+Space`, `Mod+A`, `Mod+Tab` | App launcher |
| `Mod+T` | Terminal (kitty) |
| `Mod+E` | File manager (Nautilus) |
| `Mod+Shift+E` | Search files in your home |
| `Mod+C` | Neovim |
| `Mod+F` | Firefox |
| `Ctrl+Shift+Esc` | htop |
| `Mod+V` | Clipboard history |
| `Mod+N` | Control centre and notifications |
| `Mod+Ctrl+N` | Do not disturb |
| `Mod+Shift+N` | Hide notification popups |
| `Ctrl+Alt+W` | Show or hide the bar |

**Layout**

| Keys | Action |
|------|--------|
| `Mod+arrows` | Move focus |
| `Alt+Tab` | Next window, then the next tag |
| `Mod+Shift+Ctrl+arrows` | Swap the window with its neighbour |
| `Mod+R` | Cycle the width: 1/3, 1/2, 2/3, full |
| `Mod+Shift+arrows` | Resize |
| `Mod+.`, `Mod+,` | Stack into the column on the right or left, or leave it |
| `Mod+G`, `Mod+Shift+G` | Join the window on the right as tabs, leave the group |
| `Mod+Ctrl+H`, `Mod+Ctrl+L` | Previous and next tab |
| `Mod+drag` | Move with the left button, resize with the right |

**Tags (workspaces)**

| Keys | Action |
|------|--------|
| `Mod+1`…`0` | Go to a tag; press it again to return to the previous one |
| `Mod+Shift+1`…`0` | Move the window to a tag and follow it |
| `Mod+Alt+1`…`0` | Move the window to a tag and stay |
| `Mod+Ctrl+arrows`, `Mod+wheel` | Previous and next tag |
| `Mod+Ctrl+Alt+←/→` | Move the window to the tag next door |
| `Mod+S` | Overview of every window |
| `Mod+Alt+S`, `Mod+Ctrl+S` | Send to the scratchpad, show or hide it |

**Screenshots, wallpaper, the rest**

| Keys | Action |
|------|--------|
| `Mod+P` | Screenshot of a region |
| `Mod+Ctrl+P` | Screenshot of a region, opened in an editor |
| `Mod+Alt+P`, `Print` | Screenshot of the screen |
| `Mod+Alt+←/→` | Previous and next wallpaper |
| `Mod+Shift+W` | Pick a wallpaper |
| `Alt+F10`, `Alt+F11`, `Alt+F12` | Mute, volume down, volume up |
| `Alt+F8`, `Alt+F9` | Night light on (4000 K) and off (6500 K) |
| `Mod+K` | Next keyboard layout |
| `Mod+Alt+G` | Game mode: no gaps, animations, blur or shadows |

Touchpad: three fingers left or right change window, up or down change tag;
four fingers up or down open the overview.

## Customising

A mistake is caught before it reaches the desktop: the build runs `mango -p`
on the mango config and fails on any error or warning, and `nix flake check`
validates the bar, menus, notifications and lock screen.

| To change | Edit |
|-----------|------|
| Colours of mango, bar, menus, notifications and lock screen | `home/palette.nix` |
| Terminal colours | `dotfiles/kitty/theme.conf` |
| Keybindings | `dotfiles/mango/binds.conf` |
| Window rules: floating, opacity | `dotfiles/mango/rules.conf` |
| Gaps, animations, layout, touchpad | `dotfiles/mango/config.conf` |
| Bar | `home/waybar.nix` |
| Lock and idle timings | `home/idle.py` |
| Apps | `home/desktop.nix` |
| Fonts | `hosts/common.nix`, `home/desktop.nix` |

**Wallpapers.** Put images in `~/Pictures/Wallpapers`, then `Mod+Shift+W`.
Until you choose one the wallpaper is `dotfiles/sddm/bg.png`, which is also
the login background.

**Keybindings.** A `#:` comment above a bind adds it to the cheatsheet. mango
splits arguments on commas, so a command cannot contain one: put anything
complex in a script in `dotfiles/mango/scripts/` and list it in
`home/mango-scripts.nix`.

**Monitors.** The mango config is shared, so what depends on hardware goes
in the host file:

```nix
host.mango.extraConfig = ''
  monitor_rule=name:^DP-1$,width:2560,height:1440,refresh:144,x:0,y:0,scale:1,vrr:1
'';
```

`width`, `height` and `refresh` go together. Without a rule mango uses the
monitor's preferred mode, which is not always the fastest one. Output names
and modes: `mmsg get all-monitors`.

**Laptops.** `host.laptop = true;` in the host file adds the battery to the
bar, a low-battery warning and the brightness slider in the control centre.

More in [docs/desktop.md](docs/desktop.md).

## The two hosts

| Host | Machine | Specifics |
|------|---------|-----------|
| `armoredcoreVIP` | ThinkPad T470s, Intel HD 620 | Italian keyboard with `us` on `Mod+K`, thermald, battery charge held between 75 % and 80 % |
| `armoredcoreVIF` | Desktop, i7-9700K, RTX 2070 | nvidia-open driver, a 1080p 144 Hz monitor, a VRAM fix for mango. Not installed yet: its `hardware-configuration.nix` is a placeholder. |

## Not on NixOS?

Some of the files work anywhere:

- `dotfiles/nvim/` is a regular LazyVim setup: copy it to `~/.config/nvim`.
- `dotfiles/kitty/theme.conf`, `dotfiles/zsh/p10k.zsh`, `dotfiles/cava/config`
  and `dotfiles/gtk/Tokyo-Night/` are plain files.
- `dotfiles/mango/` works with a stock mango after four changes: write your own
  `theme.conf` and `host.conf` (here `home/mango-configs.nix` generates
  them, so look there for their content), remove `ov_carousel=1` from
  `config.conf` unless you build mango with the patch in `patches/`,
  replace `exec_once=mango-session-start` with your own autostart, and put
  `scripts/` in your `PATH`.

waybar, rofi, swaync and hyprlock are configured in Nix, in `home/*.nix`.
You can read the settings there, but there is no file to copy.

## More documentation

| Guide | What is in it |
|-------|---------------|
| [docs/install.md](docs/install.md) | Installing from a USB stick, step by step, and the first boot |
| [docs/nix-and-updates.md](docs/nix-and-updates.md) | How Nix differs from pacman, `nixup`, the AI tools, rollback, cleaning up |
| [docs/desktop.md](docs/desktop.md) | How the desktop is put together: session, layout, scripts, bar, lock, monitors, NVIDIA |
| [docs/tools.md](docs/tools.md) | Dev shells, Neovim, SSH, Docker, fastfetch, Retro Suite |

## Credits

[mango](https://mangowm.github.io) · [home-manager](https://github.com/nix-community/home-manager) ·
[LazyVim](https://www.lazyvim.org) · the Tokyo-Night GTK theme from
[HyDE](https://github.com/HyDE-Project/HyDE) · sddm-astronaut ·
[llm-agents.nix](https://github.com/numtide/llm-agents.nix) ·
[nix-index-database](https://github.com/nix-community/nix-index-database) ·
[nix-flake-helium-browser](https://github.com/oxcl/nix-flake-helium-browser)
