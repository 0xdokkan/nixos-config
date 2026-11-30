{ pkgs, repoPath, hostName }:

let
  # The Codex alpha pin (home/codex-alpha.json) is not a flake input:
  # after `nix flake update` it is updated by this script.
  codexAlphaUpdate = pkgs.writeShellApplication {
    name = "codex-alpha-update";
    runtimeInputs = with pkgs; [ coreutils curl jq nix ];
    text = builtins.readFile ./codex-alpha-update.sh;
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
    readonly NIXUP_PIN_UPDATE=${codexAlphaUpdate}/bin/codex-alpha-update
    ${builtins.readFile ./nixup.sh}
  '';
}
