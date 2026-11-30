# ╔════════════════════════════════════════════════════════════════════╗
# ║  armoredcoreVIP — ThinkPad T470s: Intel Kaby Lake, HD 620, battery ║
# ║  All the rest (desktop, audio, apps, user...) is in ../common.nix  ║
# ╚════════════════════════════════════════════════════════════════════╝
{ config, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../common.nix
  ];

  networking.hostName = "armoredcoreVIP";
  # Battery in the bar, low-battery warning, brightness in the control
  # centre (hosts/options.nix; the modules in home/ read it).
  host.laptop = true;

  # ══ Italian keyboard ════════════════════════════════════════════════
  # Single source of truth for the layout: SDDM, the console
  # (console.useXkbConfig in common.nix) and mango (home/mango.nix
  # generates host.conf from here) read it. Only in mango is "us" added
  # as a second layout, because the first is not already "us": Mod+K
  # switches between it/us.
  services.xserver.xkb.layout = "it";

  # ══ CPU ═════════════════════════════════════════════════════════════
  hardware.cpu.intel.updateMicrocode = true;   # Kaby Lake, i5/i7-7xxxU

  # ══ Graphics: integrated Intel HD 620 (no nvidia here!) ═════════════
  hardware.graphics.extraPackages = with pkgs; [
    intel-media-driver   # VAAPI (hw video decoding) for Gen9.5/Kaby Lake
  ];
  # i915 already in the initrd (early KMS): the screen gets its resolution
  # straight away, without the mode switch before SDDM. This is what the
  # nixos-hardware T470s profile does; the rest of that profile
  # (microcode, VAAPI, fstrim) is already here, so no extra input.
  boot.initrd.kernelModules = [ "i915" ];
  # The mango config is shared and has no nvidia env vars: on the desktop
  # hosts/armoredcoreVIF/configuration.nix sets those variables at session
  # level, so there is still only one config ✓

  # ══ Thermals and battery ════════════════════════════════════════════
  services.thermald.enable = true;
  # UPower is shared in common.nix: it tells idle whether you are on
  # battery (the two batteries of the T470s). power-profiles-daemon
  # manages the power profiles; the percentage in the bar is read by waybar.

  # Charge thresholds for battery health: charging resumes below 75% and
  # stops at 80%, on BAT0 (internal) and BAT1 (removable). In November
  # 2026 they were at 73% and 68% of their original capacity, with the
  # thresholds at 0/100. UPower applies them (75/80 are its values for
  # this model) and remembers them in /var/lib/upower: no TLP, and
  # power-profiles-daemon stays as it is. This service turns them back on
  # at every boot, so they stay declared here.
  # One-off full charge (e.g. before a trip), until the next boot:
  #   for b in BAT0 BAT1; do busctl call org.freedesktop.UPower \
  #     /org/freedesktop/UPower/devices/battery_$b \
  #     org.freedesktop.UPower.Device EnableChargeThreshold b false; done
  systemd.services.battery-charge-threshold = {
    description = "Charge thresholds 75-80% via UPower";
    after = [ "upower.service" ];
    requires = [ "upower.service" ];
    wantedBy = [ "multi-user.target" ];
    path = [ config.systemd.package ];   # busctl
    # UPower may not have seen the batteries yet: a few attempts, then
    # it gives up (and shows up in `systemctl --failed`).
    startLimitBurst = 5;
    startLimitIntervalSec = 120;
    serviceConfig = {
      Type = "oneshot";
      Restart = "on-failure";
      RestartSec = 5;
    };
    script = ''
      for battery in /sys/class/power_supply/BAT*; do
        busctl call org.freedesktop.UPower \
          "/org/freedesktop/UPower/devices/battery_$(basename "$battery")" \
          org.freedesktop.UPower.Device EnableChargeThreshold b true
      done
    '';
  };
  # TLP remains an alternative, but it cannot coexist with
  # power-profiles-daemon (common.nix) and it writes the same thresholds:
  # turning it on means removing the service above.
  # services.tlp = {
  #   enable = true;
  #   settings = {
  #     START_CHARGE_THRESH_BAT0 = 75;
  #     STOP_CHARGE_THRESH_BAT0 = 80;
  #     START_CHARGE_THRESH_BAT1 = 75;
  #     STOP_CHARGE_THRESH_BAT1 = 80;
  #   };
  # };

  # ══ NEVER TOUCH ═════════════════════════════════════════════════════
  # Compatibility marker for stateful data, NOT a version to update:
  # it stays at the value of the first install forever.
  system.stateVersion = "26.05";
}
