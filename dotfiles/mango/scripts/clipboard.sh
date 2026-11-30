#!/usr/bin/env bash
# Mod+V and the clipboard box in the bar: cliphist's history in rofi.
# Enter copies the entry (then Ctrl+V to paste it); Shift+Del deletes
# it from the history and reopens the menu; Esc closes.
set -euo pipefail

while true; do
    status=0
    # cliphist list: "id<TAB>preview"; rofi shows only the preview.
    # Shift+Del in rofi deletes the entries of drun's history: here it
    # has to be free for the custom key (it exits with 10).
    selection=$(cliphist list |
        rofi -dmenu -i -no-custom -p clipboard -display-columns 2 \
            -kb-delete-entry '' -kb-custom-1 'Shift+Delete' \
            -mesg 'Enter copies · Shift+Del deletes') || status=$?
    case $status in
        0)
            cliphist decode <<< "$selection" | wl-copy
            exit 0
            ;;
        10) cliphist delete <<< "$selection" ;;
        *) exit 0 ;;
    esac
done
