{
  description = "Python project — interpreter and libraries in the devshell, not system-wide";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
    in
    {
      # `nix develop`, or automatic with direnv (`use flake` in the .envrc)
      # The packages are in shell.nix: edit that one.
      devShells.${system}.default = import ./shell.nix { inherit pkgs; };
    };
}
