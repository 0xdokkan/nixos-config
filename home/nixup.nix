{ pkgs, repoPath, hostName }:

let
  # The pins that are not flake inputs (home/codex-alpha.json,
  # home/learnharness.json): after `nix flake update` they are updated by
  # these scripts.
  pinScript = name: pkgs.writeShellApplication {
    inherit name;
    runtimeInputs = with pkgs; [ coreutils curl jq nix ];
    text = builtins.readFile ./${name}.sh;
  };
  codexAlphaUpdate = pinScript "codex-alpha-update";
  learnharnessUpdate = pinScript "learnharness-update";
  # One command for nixup: the first failure stops it (each script says
  # which pin it was), and nixup then names the files to restore.
  pinUpdate = pkgs.writeShellApplication {
    name = "nixup-pins";
    text = ''
      ${codexAlphaUpdate}/bin/codex-alpha-update
      ${learnharnessUpdate}/bin/learnharness-update
    '';
  };
in
pkgs.writeShellApplication {
  name = "nixup";
  runtimeInputs = with pkgs; [ coreutils git jq nix nixos-rebuild nvd util-linux ];
  text = ''
    readonly NIXUP_REPO=${pkgs.lib.escapeShellArg repoPath}
    readonly NIXUP_HOST=${pkgs.lib.escapeShellArg hostName}
    readonly NIXUP_SYSTEM=/run/current-system
    readonly NIXUP_REBUILD=${pkgs.nixos-rebuild}/bin/nixos-rebuild
    readonly NIXUP_PIN_UPDATE=${pinUpdate}/bin/nixup-pins
    ${builtins.readFile ./nixup.sh}
  '';
}
