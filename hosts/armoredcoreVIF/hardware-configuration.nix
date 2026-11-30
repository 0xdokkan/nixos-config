# ╔════════════════════════════════════════════════════════════════════╗
# ║  PLACEHOLDER — TO BE REPLACED DURING THE INSTALL!                  ║
# ║                                                                    ║
# ║  In the live environment, after mounting on /mnt:                  ║
# ║    nixos-generate-config --root /mnt                               ║
# ║    cp /mnt/etc/nixos/hardware-configuration.nix  ← HERE            ║
# ║  and commit it: it describes the hardware (UUIDs, kernel modules,  ║
# ║  mounts).                                                          ║
# ║                                                                    ║
# ║  The dummy below only serves to get the config evaluated from Arch ║
# ║  (nix flake check / nixos-rebuild build-vm) before the install.    ║
# ╚════════════════════════════════════════════════════════════════════╝
{ ... }:

{
  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
  };
}
