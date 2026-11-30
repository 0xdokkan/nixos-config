# ══ What the modules need to know about the host ═════════════════════
# hosts/<name>/configuration.nix declares it; the modules in home/
# (osConfig.host.*) and the flake checks read it. This way nobody compares
# networking.hostName with a hand-written name: a third PC, or a renamed
# host, does not silently become "the desktop".
{ lib, ... }:

{
  options.host = {
    laptop = lib.mkEnableOption
      "the laptop parts: battery in the bar, low-battery warning and brightness in the control centre";

    # There is one mango config for the two PCs (dotfiles/mango): what
    # depends on the hardware goes through here and ends up in host.conf,
    # which config.conf includes last. So it also applies to options
    # already set in the shared config: the host wins.
    mango.extraConfig = lib.mkOption {
      type = lib.types.lines;
      default = "";
      example = ''
        monitor_rule=name:^DP-1$,width:2560,height:1440,refresh:144,x:0,y:0,scale:1,vrr:1
      '';
      description = ''
        Lines added to mango's host.conf: monitor rules (resolution,
        refresh, position, scale, VRR) and options that on this host
        must win over dotfiles/mango/config.conf.
        They go through `mango -p` at build time like the rest of the config.
      '';
    };
  };
}
