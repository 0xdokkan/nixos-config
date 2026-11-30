# Python devshell — declare the libraries HERE (from nixpkgs), not with pip.
# For a package that nixpkgs does not have:
#   uv venv --python python3 && uv pip install X
# Wheels with native extensions may need extra shared libraries.
# The nixpkgs Python uses the store's loader, so nix-ld does not step in:
# declare the libraries needed in the devshell (example below), per project.
# https://github.com/nix-community/nix-ld#my-pythonnodejsrubyinterpreter-libraries-do-not-find-the-libraries-configured-by-nix-ld
{ pkgs }:

pkgs.mkShell {
  packages = with pkgs; [
    (python3.withPackages (ps: with ps; [
      # ── add/remove per project ──
      numpy
      pillow
      requests
      ipython
    ]))
    # LazyVim extras.lang.python: LSP + linter/formatter
    pyright
    ruff
    # for packages outside nixpkgs (see above)
    uv
  ];

  # Only if a wheel needs these libraries; adapt the list to the project.
  # LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath [ pkgs.stdenv.cc.cc pkgs.zlib ];
}
