{ pkgs, fastfetch ? pkgs.fastfetch }:

let
  # The snowflake takes up 44x20 cells (cells are twice as tall as they
  # are wide). 72 frames = 5 degrees each; 2 turns in 3 seconds.
  width = 44;
  height = 20;
  count = 72;
  padding = { top = 1; left = 2; right = 3; };

  # The frames are computed only once, at build time: at runtime the player
  # just reprints them (no Python or numpy in PATH).
  frames = pkgs.runCommand "nix-snowflake-3d-frames" {
    nativeBuildInputs = [ (pkgs.python3.withPackages (ps: [ ps.numpy ])) ];
  } ''
    python ${./fastfetch-spin.py} --width ${toString width} \
      --height ${toString height} --frames ${toString count} \
      --spins 2 --seconds 3 --out "$out"
  '';

  player = pkgs.writeShellApplication {
    name = "fastfetch";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      readonly SPIN_REAL=${fastfetch}/bin/fastfetch
      readonly SPIN_FRAMES=${frames}/frames.txt
      readonly SPIN_SCHEDULE=${frames}/schedule.txt
      readonly SPIN_WIDTH=${toString width}
      readonly SPIN_HEIGHT=${toString height}
      readonly SPIN_COUNT=${toString count}
      readonly SPIN_PAD_TOP=${toString padding.top}
      readonly SPIN_PAD_LEFT=${toString padding.left}
      readonly SPIN_PAD_RIGHT=${toString padding.right}
      ${builtins.readFile ./fastfetch-spin.sh}
    '';
  };
in
# The complete fastfetch package (man, completion, flashfetch) with only
# bin/fastfetch replaced by the player.
pkgs.symlinkJoin {
  name = "fastfetch-spin-${fastfetch.version or "0"}";
  paths = [ fastfetch ];
  postBuild = ''
    rm "$out/bin/fastfetch"
    ln -s ${player}/bin/fastfetch "$out/bin/fastfetch"
  '';
  passthru = {
    inherit frames player width height count;
    unwrapped = fastfetch;
    # The "logo" block of config.jsonc: same snowflake, static, same margins.
    logo = {
      type = "file-raw";
      source = "${frames}/logo.txt";
      inherit width height padding;
    };
  };
  meta.mainProgram = "fastfetch";
}
