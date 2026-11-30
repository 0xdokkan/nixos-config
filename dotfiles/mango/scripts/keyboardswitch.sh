#!/usr/bin/env bash
# Mod+K: next keyboard layout (it ↔ us on the laptop) and a short
# notification with the active one.
set -euo pipefail

mmsg dispatch switch_keyboard_layout > /dev/null
layout=$(mmsg get keyboardlayout | jq -r '.layout // empty')
notify-send -a mango -r 91190 -t 800 -i input-keyboard "${layout:-(layout)}" || true
