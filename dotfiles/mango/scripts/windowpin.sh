#!/usr/bin/env bash
# Mod+Shift+F: "pin" as in Hyprland. The window becomes floating, goes
# to the centre and stays visible on every tag (global in mango);
# pressing again puts it back in the layout, only in the current tag.
set -euo pipefail

dispatch() {
    local reply
    reply=$(mmsg dispatch "$1")
    [[ $reply == *'"success":true'* ]] || { printf 'windowpin: %s: %s\n' "$1" "$reply" >&2; exit 1; }
}

focused=$(mmsg get focusing-client)
[[ -n $(jq -r '.id // empty' <<< "$focused") ]] || exit 0
floating=$(jq -r '.is_floating' <<< "$focused")
global=$(jq -r '.is_global' <<< "$focused")

if [[ $floating == true && $global == true ]]; then
    dispatch toggleglobal
    dispatch togglefloating
else
    [[ $floating == true ]] || dispatch togglefloating
    dispatch centerwin
    [[ $global == true ]] || dispatch toggleglobal
fi
