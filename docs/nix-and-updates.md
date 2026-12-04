# Nix basics and keeping the system updated

Written for someone coming from Arch and pacman.

- [Installing software](#installing-software)
- [Where packages live](#where-packages-live)
- [Generations and rollback](#generations-and-rollback)
- [Updating with nixup](#updating-with-nixup)
- [The AI tools](#the-ai-tools)
- [Finding a package](#finding-a-package)
- [Trying software without installing it](#trying-software-without-installing-it)
- [Cleaning up](#cleaning-up)
- [Dotfiles are read-only](#dotfiles-are-read-only)
- [Unfree packages](#unfree-packages)
- [stateVersion](#stateversion)
- [When nixup fails](#when-nixup-fails)

## Installing software

There is no `pacman -S`. You install a package by writing its name in a
`.nix` file and rebuilding. There are three places for it:

| Where | For what | Example |
|-------|----------|---------|
| `environment.systemPackages` in `hosts/` | system tools, also needed by root | vim, git |
| `home.packages` in `home/` | your apps and your tools | firefox, eza |
| a project's `shell.nix` | toolchains and libraries, only inside that project | gcc, raylib |

Many programs have a **module** with its own options (`programs.kitty`,
`services.pipewire`, `programs.steam`). A module installs the package and
writes its config. Prefer it to the bare package when it exists.

## Where packages live

Everything is in `/nix/store/<hash>-name/`, one folder per package, never
modified afterwards. There is no `/usr/bin/firefox`: there is
`/nix/store/abc…-firefox-140/bin/firefox`, and the rebuild builds a tree of
links (the "profile") that ends up in your `PATH`. As a consequence:

- a binary downloaded from the internet does not find `/lib64/ld-linux…`.
  `programs.nix-ld` is enabled so that it does;
- a script starting with `#!/bin/bash` does not run, `#!/usr/bin/env bash` does;
- two versions of the same program can coexist.

## Generations and rollback

`nixos-rebuild switch` builds the new system next to the old one, then moves
one link. Each switch is a *generation*. You see them in the systemd-boot
menu: if something broke, pick the previous one.

```sh
sudo nixos-rebuild switch --flake ~/nixos-config#<host>           # apply
sudo nixos-rebuild switch --rollback                              # go back
sudo nix-env --list-generations -p /nix/var/nix/profiles/system   # history
```

A rollback restores the system. It does not restore `flake.lock` in git or
the data of your applications.

## Updating with nixup

`flake.lock` pins the exact revision of every input (nixpkgs, home-manager,
helium, llm-agents, nix-index-database). A rebuild uses those revisions and
never looks for newer ones. To update, use `nixup`, which the configuration
installs:

```sh
nixup          # update every input, check, and offer the rebuild
nixup ai       # update only the AI tools (llm-agents, the Codex and LearnHarness pins)
nixup apply    # check and offer the rebuild with the lock as it is
```

Run it from any folder as your normal user, without `sudo`. It knows that the
repository is `~/nixos-config` and which host it is on, and refuses to run on
another host or outside NixOS.

**What it does:** update the lock → `nix flake check` → build the candidate
system → compare it with the running one using `nvd` → ask `[y/N]`
(Enter alone cancels). `sudo` is requested only after you agree,
and it activates exactly the system shown in the diff. Check and build use
the same immutable snapshot of the repository. The diff lists packages, not
every configuration change.

**Before running it:**

- `nixup` and `nixup ai` need a clean checkout: check `git status` and commit
  what you want to keep, Neovim's `lazy-lock.json` included.
- It never pulls, commits or pushes. Run `git pull --ff-only` yourself when
  needed.
- New files must be tracked with `git add`. To apply local edits to tracked
  files, use `nixup apply`.
- If you change the list of inputs in `flake.nix`, run `nix flake lock`
  first, then `nixup apply`.

**Afterwards:**

- If you cancel or a step fails, the updated lock **stays in the
  repository**. Nothing is restored automatically. Fix the problem and run
  `nixup apply`, which does not look for updates again. After a failed check
  or build, `nixup` prints the `git restore` command that brings the inputs
  back; the real error is in the Nix output just above.
- `nixup` never reboots or cleans the store. After a switch, reopen your
  applications. A new kernel needs a reboot.
- Once everything works, commit and push `flake.lock`. On the other machine
  a pull and `nixup apply` are enough.

The manual way still works, also before `nixup` is installed:

```sh
cd ~/nixos-config
nix flake update && nix flake check && sudo nixos-rebuild switch --flake .#<host>
```

Not covered by any of this: Neovim plugins, Mason tools and projects with
their own lock file update separately.

## The AI tools

Claude Code, Claude Desktop and the ChatGPT desktop app come from
[numtide/llm-agents.nix](https://github.com/numtide/llm-agents.nix), whose
packaging is kept current by a bot. They follow published releases, a few
hours behind upstream; Claude Code follows its `latest` channel, which is
ahead of `stable`. OpenCode comes from nixpkgs.

**Codex CLI follows the alpha channel** (`home/codex-alpha.nix`): it is the
official prebuilt package of the latest GitHub release, alpha or stable.
Version, URL and hash are in `home/codex-alpha.json`, which `nixup` and
`nixup ai` update right after the lock (`home/codex-alpha-update.sh`).

- Alphas come out several times a day and can break. To return to the
  stable build, put `(keepAwake aiPackages.codex "codex")` back in
  `home/dev.nix`.
- Each version takes about 500 MiB in the store until the weekly cleanup.
- The Nix patches of llm-agents are missing: the app-server daemon, if you
  use it, installs and updates itself in `~/.codex`.

**LearnHarness follows the stable releases** (`home/learnharness.nix`): the
official AppImage, wrapped with `appimageTools`. It is in neither nixpkgs nor
llm-agents. Version, URL and hash are in `home/learnharness.json`, updated
by `nixup` and `nixup ai` right after the Codex pin
(`home/learnharness-update.sh`). Prereleases and drafts are skipped.

- The in-app updater stays idle (it needs `$APPIMAGE`, which the wrapper
  does not set): updates come only through the pin.
- Chats, knowledge graph, settings and keys live in `~/.config/LearnHarness`.
- To use the `claude` CLI: Settings → Providers → External CLI → Claude Code
  (off by default).

To update only these tools use `nixup ai`, or by hand:

```sh
cd ~/nixos-config
nix flake update llm-agents
nix shell nixpkgs#curl nixpkgs#jq -c bash home/codex-alpha-update.sh
nix shell nixpkgs#curl nixpkgs#jq -c bash home/learnharness-update.sh
sudo nixos-rebuild switch --flake .#<host>
```

The `llm-agents` input keeps its own nixpkgs (no `follows`), so it can be
updated without moving the system's nixpkgs and its binaries stay cached.

**The binary cache.** `https://cache.numtide.com` is enabled in `flake.nix`
and `hosts/common.nix`. Using it means trusting the binaries Numtide
publishes; they are signature-checked. At the first rebuild accept the
flake's settings when Nix asks, or add `--option accept-flake-config true`
in a non-interactive terminal. Without the cache Nix may compile Codex from
source, which is slow.

**Running them.** The CLIs are `claude` and `codex`; the apps are
`claude-desktop` and `chatgpt`, or use the launcher. The Nix packaging is
community work, the desktop payloads are the official Linux ones:
[Claude is in beta](https://support.claude.com/en/articles/10065433-install-claude-desktop)
and [ChatGPT in preview](https://learn.chatgpt.com/docs/linux/linux-app).
NixOS is not an officially supported distribution for either. ChatGPT runs
under XWayland because its native Wayland support is still experimental.
The apps download parts of themselves at runtime: the lock pins the
packages, not every component the app fetches.

## Finding a package

<https://search.nixos.org> covers packages and options;
`nix search nixpkgs firefox` works from the terminal.

To learn which package provides a missing command, just type the command:
`nix-index` answers, like `pacman -F`. The database comes prebuilt from
[nix-index-database](https://github.com/nix-community/nix-index-database),
so **you never need to run `nix-index` yourself**. `nix-locate` uses the
same database and also finds non-executable files. Nothing is installed
automatically.

The index updates with `nixup`, or alone:

```sh
cd ~/nixos-config
nix flake update nix-index-database
nixup apply
```

It follows nixos-unstable, not necessarily your exact nixpkgs revision: a
suggested package may occasionally be missing locally.

## Trying software without installing it

```sh
nix shell nixpkgs#cowsay           # a shell with cowsay in PATH; gone when you exit
nix run nixpkgs#cowsay -- hello
nix develop ~/nixos-config#rust    # one of this repository's scratch dev shells
```

## Cleaning up

Old generations and unused packages stay in the store until deleted; that
is what makes rollback possible. Cleanup is **automatic** (`nix.gc` in
`hosts/common.nix`): once a week, generations older than 14 days are removed
and the store is collected. The boot menu keeps at most 10 entries.

```sh
sudo nix-collect-garbage --delete-older-than 7d    # old generations, then collect
sudo nix-collect-garbage -d                        # ALL generations but the current one
nix store gc                                       # only unused packages
```

## Dotfiles are read-only

home-manager does not copy files into `~/.config`. It places links that
point into the store, so they are read-only: edit the repository, then
rebuild.

The deliberate exception is `~/.config/nvim`, a live link into
`~/nixos-config/dotfiles/nvim`. lazy.nvim can write its lock file there, and
`git status` shows the change for you to commit.

The desktop has no GUI settings living outside the repository: bar, menus,
notifications and lock are changed in `home/`, mango in `dotfiles/mango/`.
Only data stays local to a machine: clipboard history, the last wallpaper
(`~/.local/state/wallpaper/current`), notifications, Wi-Fi networks and
Bluetooth devices.

## Unfree packages

`allowUnfree = true` in `hosts/common.nix` allows Discord, Steam, Obsidian,
the NVIDIA driver, Claude Code and Vintage Story. Without it Nix refuses to
build them and says why. Some unfree packages are not in the binary cache
and are downloaded from the vendor at rebuild time (Vintage Story is about
600 MB).

## stateVersion

`system.stateVersion` and `home.stateVersion` are **not** the version of the
system. They tell modules that keep data on disk "I was created with 26.05,
do not migrate me by surprise". Set once and never change it, however many
times you update.

## When nixup fails

**It stops immediately with `Nix non ha restituito uno snapshot valido nello
store`.** That is the `nixup` of the generation of 29 November 2026 (its
messages were still in Italian), the first with Nix 2.35, where
`nix flake metadata` no longer creates the snapshot it announces. Later generations use `nix flake prefetch`. Switch
once by hand, without updating the inputs:

```sh
sudo nixos-rebuild switch --no-reexec --flake ~/nixos-config#<host>
```

The `nixup-snapshot` check now tests that step with the real Nix at every
`nix flake check`.

**It fails after you confirm, with `file 'nixos-config' was not found in the
Nix search path`.** An old `nixup` could not activate the candidate. Bring
the fix into the checkout of that machine, then run the same manual command
above. There is no need to set `NIX_PATH`.

In both cases return to `nixup apply` afterwards. The installed `nixup`
comes from the store, so editing `home/nixup.sh` alone does not change the
version already in your `PATH`: only a switch does.
