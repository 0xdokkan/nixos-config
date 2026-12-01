# Installing from scratch

How to put this system on a machine that has nothing on it. If NixOS is
already installed, the shorter path is in the
[README](../README.md#use-it-on-your-machine).

- [Before you start](#before-you-start)
- [Option A: minimal ISO, straight to the flake](#option-a-minimal-iso-straight-to-the-flake)
- [Option B: graphical installer first, then the flake](#option-b-graphical-installer-first-then-the-flake)
- [After the first boot](#after-the-first-boot)
- [Notes on my machines](#notes-on-my-machines)
- [Useful commands before installing](#useful-commands-before-installing)

## Before you start

- The repository must be reachable from the new machine: pushed to GitHub or
  copied to a USB stick.
- `flake.lock` must be committed. It is what guarantees that you install
  exactly the system that was built and checked beforehand.
- If the machine is not one of mine, add a host for it and change the
  personal bits first: see the table in the
  [README](../README.md#use-it-on-your-machine). The commands below use
  `armoredcoreVIP`; replace it with your host name.
- Never commit private SSH or GPG keys, tokens or shell history.

## Option A: minimal ISO, straight to the flake

### 1. Write the USB stick

Download the *Minimal* ISO from <https://nixos.org/download>. On Linux you do
not mount it: you write the image over the whole stick with `dd`.

```sh
# 1) check the download against the hash on the download page
sha256sum ~/Downloads/nixos-minimal-*.iso

# 2) find the stick: look at size and model, and be sure it is not a system disk
lsblk -o NAME,SIZE,TYPE,TRAN,MODEL,MOUNTPOINTS

# 3) unmount its partitions, if any
sudo umount /dev/sdX* 2>/dev/null

# 4) write to the WHOLE disk (sdX), never a partition (sdX1). This cannot be undone.
sudo dd if="$HOME/Downloads/nixos-minimal-XX.XX-x86_64-linux.iso" \
        of=/dev/sdX bs=4M status=progress oflag=sync
sync
```

Things that went wrong before:

- `zsh: no matches found: if=nixos-minimal-*.iso` means the wildcard matched
  nothing: check the folder and the file name.
- `dd: failed to open '~/Downloads/...'`: zsh does not expand `~` inside
  `if=~/...`. Use `$HOME` or the full path.
- The stick can get a different letter each time you plug it in: run `lsblk`
  again before every `dd`.

### 2. Boot and get online

Boot from the stick in UEFI mode, not legacy (F12 on a ThinkPad). In the ISO
menu choose the **LTS** kernel: it only applies to the live session.

With an ethernet cable the network already works. On Wi-Fi, the minimal ISO
ships NetworkManager, and that is the way that works:

```sh
nmcli device wifi connect "NetworkName" password "password"
ping -c 3 nixos.org
```

If `nmcli` says the device is unavailable, run
`sudo systemctl restart NetworkManager` and try again. Do not follow the
`wpa_cli` route from the NixOS manual: on the 26.05 ISO wpa_supplicant starts
before the card exists and never manages it.

<details>
<summary>Plan B, if NetworkManager is missing</summary>

Start wpa_supplicant by hand, then set the address yourself. Replace
`wlp58s0` with your interface (`ip link`) and the addresses with ones valid
on your network.

```sh
wpa_passphrase "NetworkName" "password" | sudo tee /tmp/wpa.conf
sudo wpa_supplicant -B -i wlp58s0 -c /tmp/wpa.conf
sudo ip addr add 192.168.1.77/24 dev wlp58s0
sudo ip route add default via 192.168.1.1
echo "nameserver 1.1.1.1" | sudo tee /etc/resolv.conf
```

</details>

The live session starts with a US keyboard. For another layout:

```sh
sudo loadkeys it
```

The installed system does not need this: the host declares
`services.xserver.xkb.layout`, and SDDM, the console and mango read it.

### 3. Partition the disk

> **This erases the disk.** Run `lsblk -o NAME,SIZE,MODEL` first and be
> certain of the device name.

A simple scheme: a 1 GiB EFI partition and the rest as ext4. There is no swap
partition because the system uses zram. The labels `boot` and `nixos` are
the ones the placeholder hardware file and the commands below expect.

```sh
sudo -i
parted /dev/nvme0n1 -- mklabel gpt
parted /dev/nvme0n1 -- mkpart ESP fat32 1MiB 1GiB
parted /dev/nvme0n1 -- set 1 esp on
parted /dev/nvme0n1 -- mkpart root ext4 1GiB 100%
mkfs.fat -F 32 -n boot /dev/nvme0n1p1
mkfs.ext4 -L nixos /dev/nvme0n1p2

mount /dev/disk/by-label/nixos /mnt
mkdir -p /mnt/boot
mount -o umask=077 /dev/disk/by-label/boot /mnt/boot
```

Disk encryption is possible, but it changes both the partitions and the
hardware file: plan it before formatting.

### 4. Get the repository and the real hardware file

```sh
nixos-generate-config --root /mnt
# writes /mnt/etc/nixos/{configuration,hardware-configuration}.nix.
# Ignore the first; the second describes the real hardware (UUIDs, modules).

git clone https://github.com/<you>/nixos-config /mnt/etc/nixos-config
# no git? nix shell nixpkgs#git
cp /mnt/etc/nixos/hardware-configuration.nix \
   /mnt/etc/nixos-config/hosts/armoredcoreVIP/hardware-configuration.nix
cd /mnt/etc/nixos-config && git add -A
```

The `git add` is required. Flakes only see tracked files: without it
`nixos-install` would still use the placeholder and not find the disk.

### 5. Install

```sh
nixos-install --flake /mnt/etc/nixos-config#armoredcoreVIP
reboot
```

At the end it asks for the **root** password. The user's password is
`cambiami` until you change it.

## Option B: graphical installer first, then the flake

This only makes sense with the graphical ISO (Calamares). With the minimal
ISO you partition and run `nixos-generate-config` by hand anyway, so you are
already at step 3 of option A.

**1. Install NixOS normally.** In the installer choose:

- the user name the configuration uses (`dokkan` here). The password you set
  is kept: `initialPassword` only applies when the flake creates the user;
- no desktop: it will be mango, and anything chosen here is removed at the
  first switch;
- systemd-boot, UEFI.

**2. First boot, in a terminal.** git and flakes are not there yet:

```sh
nix-shell -p git
git clone https://github.com/<you>/nixos-config ~/nixos-config
cd ~/nixos-config
```

**3. Copy the real hardware file into the repository.** This is the step you
cannot skip. The placeholder looks for a disk labelled `nixos`, which the
graphical installer does not create (it uses UUIDs). Without this copy the
rebuild succeeds, and then the new generation cannot find its root at boot.

```sh
cp /etc/nixos/hardware-configuration.nix hosts/armoredcoreVIP/
git add hosts/armoredcoreVIP/hardware-configuration.nix
git diff --cached | head -40    # the UUIDs should be there
```

**4. The first switch.** Flakes are enabled by hand this one time; afterwards
the configuration enables them itself.

```sh
sudo nixos-rebuild switch --flake ~/nixos-config#armoredcoreVIP \
  --option experimental-features "nix-command flakes"
reboot     # SDDM, then mango
```

**5. Commit** the hardware file and push. `/etc/nixos/configuration.nix` from
the installer is no longer used and can be deleted.

## After the first boot

1. Log in (`dokkan` / `cambiami`) and run `passwd` straight away.
2. With option A, move the repository to `~/nixos-config` and make it yours:

   ```sh
   sudo mv /etc/nixos-config ~/nixos-config
   sudo chown -R dokkan:users ~/nixos-config
   ```

   Until you do, `~/.config/nvim` is a broken link and Neovim starts without
   LazyVim.
3. Commit the real hardware file and push.
4. Open `nvim`: lazy.nvim downloads the plugins pinned in
   `dotfiles/nvim/lazy-lock.json`.
5. Sign in where needed: `mullvad account login`, Steam,
   `sudo zerotier-cli join <network-id>` (then authorise the machine from
   the ZeroTier network).
6. From here on: edit, then
   `sudo nixos-rebuild switch --flake ~/nixos-config#<host>`, or `nixup apply`.

## Notes on my machines

**ThinkPad T470s (`armoredcoreVIP`).** Installed with option A in September
2026; its real hardware file is in the repository. One NVMe disk,
`/dev/nvme0n1`. Italian keyboard, so `sudo loadkeys it` in the live session.

**Desktop (`armoredcoreVIF`).** Not installed yet. It has three disks and
none is empty:

| Disk | Today | Holds |
|------|-------|-------|
| Crucial MX500, 500 GB | `/dev/sdb` | Arch Linux |
| Toshiba NVMe, 256 GB | `/dev/nvme0n1` | Windows, with its own EFI partition |
| WD, 1 TB | `/dev/sda` | NTFS data |

`sda` and `sdb` can swap between boots: check the model with
`lsblk -o NAME,SIZE,MODEL` before `parted`. Decide which disk to erase, or
plan a proper dual boot first.

## Useful commands before installing

These run on any machine with Nix, from a checkout of the repository.
Remember to `git add` new files first.

```sh
# evaluate both hosts and run every check
nix flake check

# build a whole system into /nix/store without installing anything
# (the definitive test; it takes space, free it later with `nix store gc`)
nix build .#nixosConfigurations.armoredcoreVIP.config.system.build.toplevel

# the desktop in a VM, with screenshots in result/
nix build .#desktop-preview
```

A system built this way can serve as a cache during the install, so the
packages come from the LAN instead of the internet. From the live session,
with SSH access to the machine that built it (sshd is off in this
configuration: [how to turn it on](tools.md#ssh)):

```sh
nix copy --from ssh://user@192.168.1.12 /nix/store/<hash>-nixos-system-armoredcoreVIP-*
```
