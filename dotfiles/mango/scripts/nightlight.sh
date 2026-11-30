#!/usr/bin/env bash
# Night light with wl-gammarelay-rs (user service, home/session.nix).
#   on / off  4000 K / 6500 K (like Alt+F8 / Alt+F9)
#   toggle    the moon button in the control centre: swaync passes the
#             new state in SWAYNC_TOGGLE_STATE; from a terminal it flips
#   status    "true" if it is on: swaync reads it for the button's state
set -euo pipefail

NIGHT=4000
DAY=6500

temperature() {
    # busctl output: "q 6500"
    busctl --user get-property rs.wl-gammarelay / rs.wl.gammarelay Temperature |
        awk '{ print $2 }'
}

set_temperature() {
    busctl --user set-property rs.wl-gammarelay / rs.wl.gammarelay Temperature q "$1"
}

case ${1:-} in
    on) set_temperature "$NIGHT" ;;
    off) set_temperature "$DAY" ;;
    toggle)
        case ${SWAYNC_TOGGLE_STATE:-} in
            true) set_temperature "$NIGHT" ;;
            false) set_temperature "$DAY" ;;
            *)
                if (( $(temperature) < DAY )); then
                    set_temperature "$DAY"
                else
                    set_temperature "$NIGHT"
                fi
                ;;
        esac
        ;;
    status)
        # Without wl-gammarelay (service stopped) the light is off.
        current=$(temperature 2> /dev/null) || current=$DAY
        if (( ${current:-$DAY} < DAY )); then echo true; else echo false; fi
        ;;
    *)
        printf 'usage: %s on|off|toggle|status\n' "${0##*/}" >&2
        exit 2
        ;;
esac
