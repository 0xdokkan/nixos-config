# Odin devshell — used both by `nix develop ~/nixos-config#odin` (scratch)
# and by the flake.nix of every project created from the template.
{ pkgs }:

let
  # nixpkgs makes vendor:raylib link the raylib found in the shell and
  # deletes the prebuilt one that Odin ships (on NixOS it would not find
  # the system libraries). But vendor:raylib/rlgl still asks for the
  # deleted file, so importing it fails at link time
  # ("cannot find ...linux/libraylib.a").
  # This is the compiler's library folder, as links to the original,
  # with that one line pointed at the same raylib. odin and ols read
  # ODIN_ROOT from the environment (below). If nixpkgs fixes it, sed
  # finds nothing to change and the check still passes.
  odinRoot = pkgs.runCommandLocal "odin-root-rlgl-system-raylib" { } ''
    cp -rs ${pkgs.odin}/share $out
    chmod u+w $out/vendor/raylib/rlgl
    rlgl=$out/vendor/raylib/rlgl/rlgl.odin
    rm $rlgl
    sed 's|"\.\./linux/libraylib\.so\.[0-9]*" when RAYLIB_SHARED else "\.\./linux/libraylib\.a"|"system:raylib"|' \
      ${pkgs.odin}/share/vendor/raylib/rlgl/rlgl.odin > $rlgl
    ! grep -q '"\.\./linux/' $rlgl
  '';
in
pkgs.mkShell {
  packages = with pkgs; [
    # compiler; it carries its own clang for linking
    odin
    # editor: ols for nvim (LazyVim has no Odin extra: the server is
    # declared in lua/plugins/odin.lua of the nvim config) and odinfmt
    ols
    # debug
    gdb
    # `import rl "vendor:raylib"` links this one (see above).
    # RAYLIB_SHARED is ignored: the library is always the shared one.
    raylib
    # for build scripts that look for raylib and for a clang in PATH
    pkg-config
    clang
  ];

  ODIN_ROOT = odinRoot;
}
