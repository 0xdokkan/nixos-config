{ pkgs }:

pkgs.runCommand "idle-checked" {
  nativeBuildInputs = [ pkgs.python3 ];
} ''
  # All processes and D-Bus reads are simulated: no lock/suspend.
  # The hyprlock source is needed for the check on the confirmation line.
  python ${./idle.py} ${../home/idle.py} ${pkgs.hyprlock.src}
  touch "$out"
''
