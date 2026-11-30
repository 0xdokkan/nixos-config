#!/usr/bin/env bash
# Screenshots with grim (+ slurp for the region, swappy to annotate).
#   region  a region chosen with the mouse (Mod+P)
#   edit    a region, opened in swappy (Mod+Ctrl+P): swappy saves it,
#           in the same folder (home/desktop.nix)
#   screen  the focused screen (Mod+Alt+P, Print)
# It ends up in ~/Pictures/Screenshots with the name niri used, in the
# clipboard and in a notification. Esc during the selection cancels
# without errors.
set -euo pipefail

dir=${SCREENSHOT_DIR:-$HOME/Pictures/Screenshots}
file=$dir/$(date '+screenshot from %Y-%m-%d %H-%M-%S.png')

case ${1:-} in
    region)
        geometry=$(slurp -d) || exit 0
        mkdir -p "$dir"
        grim -g "$geometry" "$file"
        ;;
    edit)
        geometry=$(slurp -d) || exit 0
        grim -g "$geometry" - | swappy -f -
        exit 0
        ;;
    screen)
        output=$(mmsg get all-monitors | jq -r 'first(.monitors[] | select(.active)) | .name')
        mkdir -p "$dir"
        grim -o "$output" "$file"
        ;;
    *)
        printf 'usage: %s region|edit|screen\n' "${0##*/}" >&2
        exit 2
        ;;
esac

wl-copy --type image/png < "$file"
notify-send -a screenshot -i "$file" 'Screenshot saved' "${file/#"$HOME"/\~}" || true
