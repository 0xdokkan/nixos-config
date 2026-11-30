# Rust devshell — STABLE toolchain from nixpkgs (no rustup: on NixOS the
# toolchains downloaded by rustup do not find the system libraries).
# If you ever need nightly: the `oxalica/rust-overlay` or `fenix` input.
{ pkgs }:

pkgs.mkShell {
  packages = with pkgs; [
    cargo
    rustc
    rust-analyzer   # LazyVim extras.lang.rust
    clippy
    rustfmt
    # crates with C dependencies (openssl-sys & co.) find them this way:
    pkg-config
    openssl
    gdb
  ];

  # rust-analyzer wants the std sources
  RUST_SRC_PATH = "${pkgs.rustPlatform.rustLibSrc}";
}
