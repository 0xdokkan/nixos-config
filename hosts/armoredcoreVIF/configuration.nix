# ╔════════════════════════════════════════════════════════════════════╗
# ║  armoredcoreVIF — desktop: i7-9700K, GeForce RTX 2070 (nvidia-open)║
# ║  All the rest (desktop, audio, apps, user...) is in ../common.nix  ║
# ╚════════════════════════════════════════════════════════════════════╝
{ config, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../common.nix
  ];

  networking.hostName = "armoredcoreVIF";

  # host.laptop stays false (hosts/options.nix): no battery in the bar,
  # no batsignal, no brightness in the control centre.

  # Keyboard: US, i.e. the default of services.xserver.xkb.layout.
  # (the laptop declares "it" instead — see hosts/armoredcoreVIP)

  # ══ CPU ═════════════════════════════════════════════════════════════
  hardware.cpu.intel.updateMicrocode = true;   # Coffee Lake, i7-9700K

  # ══ Graphics: RTX 2070 ══════════════════════════════════════════════
  # On Arch: nvidia-open-dkms + nvidia-utils. Here nix builds the kernel
  # module for the kernel you are running, no dkms to keep alive.
  services.xserver.videoDrivers = [ "nvidia" ];   # applies to wayland too
  hardware.nvidia = {
    # mandatory with drivers >= 560: the RTX 2070 (Turing) is supported
    # by the open modules, exactly like nvidia-open-dkms on Arch
    open = true;
    # DRM KMS: without this mango/wayland do not start with nvidia
    modesetting.enable = true;
    # nvidia-settings (GUI)
    nvidiaSettings = true;
    # The default is the "stable" branch of nixpkgs: at the end of November
    # 2026 that is 620.73.04, the same as nvidia-open-dkms on Arch. If one
    # day it falls behind and you want the latest, uncomment (it can break
    # with brand-new kernels, your call)
    # package = config.boot.kernelPackages.nvidiaPackages.latest;
    # Suspend/resume: saves the VRAM before sleep
    # (NVreg_PreserveVideoMemoryAllocations), otherwise on Wayland the
    # windows can come back black or corrupted on resume. With open drivers
    # >= 595 NixOS uses the kernel's suspend notifiers, no systemd services.
    powerManagement.enable = true;
  };
  hardware.graphics.extraPackages = with pkgs; [
    nvidia-vaapi-driver   # VAAPI via NVDEC (was the flatpak extension on Arch)
  ];

  # ══ The nvidia env vars that were in the Hyprland/HyDE config ═══════
  # The mango config is shared with the laptop and does not have them: here
  # we put them in the user session, so mango and what it launches inherit
  # them. GBM_BACKEND and __GLX_VENDOR_LIBRARY_NAME are no longer needed
  # with recent drivers (GBM and glvnd find nvidia by themselves) and
  # GBM_BACKEND is the prime suspect when Firefox/Electron crash: put them
  # back only if they are needed.
  environment.sessionVariables = {
    LIBVA_DRIVER_NAME = "nvidia";
    __GL_VRR_ALLOWED = "1";
  };

  # ══ mango on NVIDIA: VRAM ═══════════════════════════════════════════
  # The driver does not return to the pool the VRAM freed by Wayland
  # compositors: a compositor gets to around 1 GiB instead of ~100 MiB
  # (check with nvtop). NVIDIA already has a "No VidMem Reuse" profile for
  # Hyprland, kwin, mutter, Xwayland... picked by process name, and
  # "mango" is not there: it is the same fix niri needed (its wiki,
  # docs/wiki/Nvidia.md), with mango's name.
  environment.etc."nvidia/nvidia-application-profiles-rc.d/50-limit-free-buffer-pool-in-wayland-compositors.json".text =
    builtins.toJSON {
      rules = [
        {
          pattern = { feature = "procname"; matches = "mango"; };
          profile = "Limit Free Buffer Pool On Wayland Compositors";
        }
      ];
      profiles = [
        {
          name = "Limit Free Buffer Pool On Wayland Compositors";
          settings = [ { key = "GLVidHeapReuseRatio"; value = 0; } ];
        }
      ];
    };

  # ══ mango: the desktop's monitor ════════════════════════════════════
  # Just one: ASUS VG279, 27" 1920x1080, on the RTX 2070's DisplayPort
  # (output DP-1). Data read on Arch on 2026-11-30 with `niri msg outputs`
  # and from the EDID.
  #
  # Lines added to host.conf, the last file the mango config includes
  # (hosts/options.nix): monitor rules (resolution, refresh, position,
  # scale, VRR) and whatever must win over the shared config here. They
  # go through `mango -p` like everything else: one wrong key and the
  # system does not build. In a rule, width, height and refresh must be
  # given together. Output names and modes: `niri msg outputs` on Arch,
  # `mmsg get all-monitors` under mango.
  #
  # refresh:144 — the VG279's preferred mode is 1920x1080 at 60 Hz (on
  #   Arch it ran there) and without a rule mango would use that. Among
  #   the modes with the same resolution mango takes the one closest to
  #   the number written: here 143.999 Hz. The others: 120, 100, 85, 60, 50.
  # vrr:0 — the EDID declares 40-144 Hz, but on Arch the driver does not
  #   present the output as VRR-capable (niri: "not supported"). If that
  #   changes (for example by turning on Adaptive-Sync in the monitor's
  #   menu) set vrr:1: mango tries it and, if the driver refuses, stays
  #   without.
  # name — this is the name of the port: with the cable in the other
  #   DisplayPort the output becomes DP-2 and the rule no longer applies
  #   (you are back at 60 Hz).
  host.mango.extraConfig = ''
    monitor_rule=name:^DP-1$,width:1920,height:1080,refresh:144,x:0,y:0,scale:1,vrr:0
  '';

  # If the cursor misbehaves (disappears or leaves trails), mango is wlroots:
  # add WLR_NO_HARDWARE_CURSORS = "1" to the sessionVariables above.
  # Not by default: not every NVIDIA system needs it.

  # ══ NEVER TOUCH ═════════════════════════════════════════════════════
  # Compatibility marker for stateful data, NOT a version to update:
  # it stays at the value of the first install forever.
  system.stateVersion = "26.05";
}
