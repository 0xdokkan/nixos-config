#!/usr/bin/env bash
# Mod+Q / Alt+F4: closes the focused window. If it is Steam it only
# hides it (unmap of the X11 window): Steam stays open in the tray and
# launching it again from rofi shows it again. If xdotool fails, it
# closes it normally like all the others.
set -euo pipefail

app=$(mmsg get focusing-client | jq -r '.appid // empty')

if [[ ${app,,} == steam ]] && xdotool getactivewindow windowunmap; then
    exit 0
fi
mmsg dispatch killclient > /dev/null
