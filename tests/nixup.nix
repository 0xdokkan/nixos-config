{ pkgs }:

let
  snapshot = pkgs.writeTextDir "flake.nix" "{ outputs = _: {}; }";
in
pkgs.runCommand "nixup-checked" {
  nativeBuildInputs = [
    pkgs.bashNonInteractive
    pkgs.coreutils
    pkgs.git
    pkgs.jq
    pkgs.util-linux
    pkgs.python3
  ];
} ''
  # Nix, nvd, sudo and the host name are replaced by the stubs of the test.
  # Git/flock/jq stay real. The nixos-rebuild dispatcher locked by the flake
  # is imported with build and activation intercepted: no network or switch.
  python ${./nixup.py} ${../home/nixup.sh} ${snapshot} ${pkgs.nixos-rebuild.src}
  touch "$out"
''
