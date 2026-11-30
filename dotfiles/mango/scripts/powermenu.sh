#!/usr/bin/env bash
# Mod+Backspace, and the power button in the bar and in the control
# centre: a rofi menu to lock, log out or shut down.
# Suspending locks the screen first (swayidle's before-sleep, idle.py).
set -euo pipefail

entries=(
    '󰌾  Lock'
    '󰍃  Log out'
    '󰤄  Suspend'
    '󰜉  Reboot'
    '󰐥  Shut down'
)

# -format i: rofi answers with the row number, not with the text.
choice=$(printf '%s\n' "${entries[@]}" |
    rofi -dmenu -i -no-custom -format i -p session \
        -theme-str 'listview { lines: 5; }') || exit 0

case $choice in
    0) loginctl lock-session ;;
    1) mmsg dispatch quit > /dev/null ;;
    2) systemctl suspend ;;
    3) systemctl reboot ;;
    4) systemctl poweroff ;;
    *) exit 0 ;;
esac
