# Tools and extras

- [Dev shells](#dev-shells)
- [Neovim: LazyVim, Mason and Nix](#neovim-lazyvim-mason-and-nix)
- [Claude Code and Codex keep the machine awake](#claude-code-and-codex-keep-the-machine-awake)
- [SSH](#ssh)
- [Docker](#docker)
- [Firmware updates](#firmware-updates)
- [fastfetch](#fastfetch)
- [Retro Suite](#retro-suite)

## Dev shells

The system has **no compilers**. Each project gets its own shell:

```sh
mkdir engine && cd engine
nix flake init -t ~/nixos-config#c    # or #rust, #zig, #python, #odin, #go
direnv allow                          # from now on, entering the folder loads the tools
nvim .                                # clangd is found in the shell's PATH
```

| Template | Contains |
|----------|----------|
| `c` | gcc, meson, ninja, cmake, clangd, gdb, raylib, bullet |
| `rust` | cargo, rustc, rust-analyzer, clippy |
| `zig` | zig, zls |
| `python` | the interpreter with libraries from nixpkgs, pyright, ruff, uv |
| `odin` | odin, ols, gdb, raylib |
| `go` | go, gopls, goimports, gofumpt, golangci-lint, delve |

To add a library, add a line to the project's `shell.nix` and run
`direnv reload`. To try two lines without a project:
`nix develop ~/nixos-config#rust`.

**Odin and raylib.** `vendor:raylib` and `vendor:raylib/rlgl` link the
raylib from the dev shell, always as a shared library: nixpkgs removes the
prebuilt one that Odin ships, and the shell's `ODIN_ROOT` fixes `rlgl`,
which nixpkgs leaves pointing at the removed file. A program built in the
shell loads raylib and libc from `/nix/store`, so it only runs on a machine
that has those paths: it is not a build to hand to someone else.

Neovim uses `ols` from the shell (`dotfiles/nvim/lua/plugins/odin.lua`);
Mason never installs it, so outside the shell there is no Odin language
server. Formatting on save is off for Odin, because `odinfmt` would rewrite
files written in another style: set `enable_format = true` in that file to
turn it on.

There is also a CTF shell with gdb and gef, pwntools, radare2, binwalk,
tshark, nmap and more:

```sh
nix develop ~/nixos-config#ctf
```

**Python and binary wheels.** For packages that are not in nixpkgs, use
`uv venv --python python3` and then `uv pip install X`. Native extensions
may need other shared libraries, and with the nixpkgs Python `nix-ld` does
not provide them automatically. The Python template shows how to set
`LD_LIBRARY_PATH` inside the dev shell only. See the
[nix-ld FAQ](https://github.com/nix-community/nix-ld#my-pythonnodejsrubyinterpreter-libraries-do-not-find-the-libraries-configured-by-nix-ld).

## Neovim: LazyVim, Mason and Nix

`~/.config/nvim` is a live link into `dotfiles/nvim`, so lazy.nvim keeps
downloading and updating plugins as usual and `lazy-lock.json` stays
writable. Commit it when it changes.

Mason manages external tools (language servers, formatters). The override in
`dotfiles/nvim/lua/plugins/nix.lua` avoids installing a tool twice when Nix
already provides it:

- With Nix binaries in `PATH`, they take precedence over Mason's.
- Language servers found in the store use `mason = false`. For formatters
  and other tools, only those with a known replacement are removed from
  Mason's auto-install list. `lua-language-server`, `nil` and `stylua`
  already come with the Neovim wrapper.
- Anything missing is still installed by Mason: this is not a
  zero-download setup. No existing Mason package is deleted.
- Without a Nix environment the override does nothing and LazyVim behaves
  normally.

Project toolchains and language servers live in dev shells: enter with
`nix develop` or wait for direnv, **then start `nvim`**. A shell opened
elsewhere does not change an editor that is already running.

The Java extra does not add Mason's Lombok jar when `jdtls` comes from Nix:
provide Lombok from the Java package or dev shell. Debug adapters such as
codelldb are still handled by Mason, because they need their own libraries
and not just an executable. References:
[LSP in LazyVim](https://www.lazyvim.org/plugins/lsp),
[Mason configuration](https://github.com/mason-org/mason.nvim#default-configuration).

## Claude Code and Codex keep the machine awake

The `claude` and `codex` commands are wrapped with
`systemd-inhibit --what=sleep --mode=block` (`home/dev.nix`), so the machine
does not suspend while a session is open. Use them as usual.

- Automatic lock and screen-off still happen.
- The protection lasts while the CLI is open, even when it is waiting at a
  prompt, and is released on exit. Each instance holds its own inhibitor;
  subcommands such as `codex exec` are covered for as long as they run.
- A manual suspend can also be blocked while a CLI is open: close them
  first.
- Closing the lid keeps logind's behaviour. To leave a job running, keep
  the lid open.
- Only the commands in `PATH` are wrapped. Running the original binary
  directly, or sessions started by the desktop apps, bypass it.

```sh
systemd-inhibit --list
```

## SSH

sshd is enabled on every host (`hosts/common.nix`), port 22 is open, and it
accepts **keys only**: no passwords, no root. Whoever holds the private half
of a `.pub` listed in `users.users.<user>.openssh.authorizedKeys.keyFiles`
can log in.

> If you cloned this repository, `dotfiles/ssh/id_ed25519.pub` is **my** key.
> Replace it with yours before you rebuild.

**Connecting.** The private key stays on the machine you connect *from*:

```sh
ssh dokkan@armoredcoreVIP
ssh dokkan@192.168.x.y        # if the name does not resolve: `ip a` on the target
```

**Adding a machine.** One new key per machine, and no secret file to move
around:

```sh
ssh-keygen -t ed25519 -C "dokkan@armoredcoreVIP"
cp ~/.ssh/id_ed25519.pub ~/nixos-config/dotfiles/ssh/id_ed25519_armoredcoreVIP.pub
```

Then in `hosts/common.nix`:

```nix
openssh.authorizedKeys.keyFiles = [
  ../dotfiles/ssh/id_ed25519.pub
  ../dotfiles/ssh/id_ed25519_armoredcoreVIP.pub
];
```

Rebuild, commit, push: after its next rebuild the other host accepts the key
too. Lost a machine? Remove its line and rebuild, and that key is dead.

**Passwords, if you ever want them.** Not the default, but your choice:

```nix
# only from the home network; keys still required from outside
services.openssh.extraConfig = ''
  Match Address 192.168.0.0/16,10.0.0.0/8
    PasswordAuthentication yes
'';

# from anywhere: then the password must be LONG
services.openssh.settings.PasswordAuthentication = true;
```

Leave `PermitRootLogin = "no"`: log in as your user, then `sudo`.

## Docker

- `dockerd` does not start at boot: the socket starts it at the first
  `docker` command. Containers with `--restart=always` therefore do not
  come back by themselves after a reboot.
- Ports published with `-p 8080:80` listen on `127.0.0.1` only, because
  Docker writes its own iptables rules that bypass the NixOS firewall. To
  expose a port to the network on purpose: `-p 0.0.0.0:8080:80`.
- Once a week `docker system prune` removes stopped containers, untagged
  images, unused networks and the build cache.

## Firmware updates

`services.fwupd` is enabled:

```sh
fwupdmgr refresh
fwupdmgr get-updates
fwupdmgr update
```

## fastfetch

The layout and modules are in `dotfiles/fastfetch/config.jsonc`.
`home/shell.nix` produces the real config by replacing the `@LOGO@` and
`@IMAGES@` placeholders with store paths.

**The 3D snowflake.** `fastfetch` with no arguments, in a terminal, spins
the NixOS logo in 3D next to the info: two turns, then it stops facing you.
Any key jumps to the last frame.

```sh
FASTFETCH_SPIN=loop fastfetch   # spin until a key is pressed
FASTFETCH_SPIN=off fastfetch    # still, like plain fastfetch
fastfetch --any-option          # with arguments: plain fastfetch
```

When it does not spin (arguments, a pipe, a terminal that is too short) the
logo is the same snowflake in its front frame. The shape is the real
geometry of the official SVG (`nixos-icons`), six lambdas extruded into a
solid. `home/fastfetch-spin.py` lights it and turns it into ASCII with
Tokyo Night colours **at build time**, for 72 angles;
`home/fastfetch-spin.sh` (the `fastfetch` in `PATH`) prints the frames next
to the real fastfetch output. Size, frame count, turns and duration are in
`home/fastfetch-spin.nix`.

**Using an image instead.** Copy the file to `images/`, replace `@LOGO@` in
the jsonc with the example block from the comment at the top of that file
(using `"@IMAGES@/your-file.png"`), and remove `programs.fastfetch.package`
from `home/shell.nix`. `git add`, rebuild. Images only show in kitty; on a
tty or over SSH fastfetch falls back to the classic ASCII logo.

**Modules.** The `"modules"` list is the order of the lines. Names:
`fastfetch --list-modules`. A module can be configured as an object, for
example `{ "type": "disk", "folders": "/" }`. Reference:
<https://github.com/fastfetch-cli/fastfetch/wiki/Configuration>.

**Testing without a rebuild.** The jsonc in the repository is not valid by
itself (`@LOGO@` only becomes JSON at build time). After `git add`, build
the generated config and pass it to fastfetch:

```sh
nix build '.#nixosConfigurations.armoredcoreVIP.config.home-manager.users.dokkan.xdg.configFile."fastfetch/config.jsonc".source'
fastfetch --config ./result
```

**At terminal start.** Today a new terminal runs `pokemon-colorscripts`
(`dotfiles/zsh/extra.zsh`). Change that line to run fastfetch instead, or
as well.

## Retro Suite

`home/retro-suite.nix` installs **Retro Suite**, a small rofi menu for three
classics, each with a pinned RetroArch core:

| Game | Core | File to pick |
|------|------|--------------|
| Metroid: Zero Mission | mGBA | `.gba` |
| Castlevania: Symphony of the Night | Beetle PSX | `.chd`, or `.cue` with all its BIN files |
| Super Metroid | Snes9x | `.sfc` or `.smc` |

Search **Retro Suite** in the launcher (`Mod+Space`) or run `retro-suite`.
The first time you start a game you choose your file; the **Choose or
change a game file** entry replaces it later. The suite only stores the path:
it never copies, downloads or ships ROMs. BIN files stay next to their CUE
with their original names.

**Controls**, the same for the three cores: **F1** RetroArch menu, **F2**
save state, **F4** load state, **Esc** quit. In-game saves work as usual;
states are never loaded automatically. RetroArch has profiles for the
controllers it recognises, and settings and remaps can be changed in its
menu.

**PlayStation BIOS.** The core includes **OpenBIOS**, so no external BIOS is
required. The menu can also import an original SCPH-5500/5501/5502: it
checks the hash, copies only recognised files and names them as the core
expects, without touching the original. See the
[Beetle PSX documentation](https://docs.libretro.com/library/beetle_psx/).
Whether a given dump works can only be verified by starting the game.

**Where things are**, with the default XDG folders:

| Path | Content |
|------|---------|
| `~/.config/retro-suite/library.json` | which file belongs to which game |
| `~/.config/retro-suite/<game>.cfg` | RetroArch settings, separate per game |
| `~/.local/share/retro-suite/` | BIOS, saves, states and screenshots |
| `~/.local/state/retro-suite/` | the log of the last run, and a lock against two instances of the same game |

The **Open saves and BIOS** entry opens the folder to include in your
backups. Avoid renaming a ROM after you have started playing: save names
depend on the file name, and changing dump may mean moving compatible saves
by hand. The suite's settings are separate from any RetroArch you already
use.

To start a game directly:

```sh
retro-suite --game zero-mission
retro-suite --game symphony
retro-suite --game super-metroid
```

To build only the suite: `nix build .#retro-suite`. The flake checks cover
associating and removing games, paths, CUE files, BIOS import and save
protection, all without any ROM.
