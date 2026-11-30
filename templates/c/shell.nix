# C devshell — used both by `nix develop ~/nixos-config#c` (scratch)
# and by the flake.nix of every project created from the template.
{ pkgs }:

pkgs.mkShell {
  packages = with pkgs; [
    # toolchain
    gcc
    gnumake
    meson
    ninja
    cmake
    pkg-config
    # editor: clangd for LazyVim (extras.lang.clangd) + clang-format
    clang-tools
    # debug
    gdb
    valgrind
    # the engine's libraries — remove/add per project
    raylib
    bullet
  ];
}
