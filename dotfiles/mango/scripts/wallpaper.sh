#!/usr/bin/env bash
# Wallpaper with awww (user service, home/session.nix).
#   next / prev  next / previous image in ~/Pictures/Wallpapers
#                (Mod+Alt+→ / ←), in name order, starting over at the end
#   pick         choose from rofi with the previews (Mod+Shift+W)
#   restore      at login (wallpaper service): the last choice or, the
#                first time, the stock wallpaper ($WALLPAPER_DEFAULT)
# The last choice is kept in ~/.local/state/wallpaper/current.
set -euo pipefail

dir=${WALLPAPER_DIR:-$HOME/Pictures/Wallpapers}
state=${XDG_STATE_HOME:-$HOME/.local/state}/wallpaper/current
# A circle that grows from the centre of the screen.
transition=(--transition-type grow --transition-duration 1 --transition-fps 60)

# The images in the folder, one per element of "images". Names with a
# newline would fit neither in rofi nor in the state file: they are skipped.
load() {
    images=()
    local image
    while IFS= read -r -d '' image; do
        if [[ $image != *$'\n'* ]]; then
            images+=("$image")
        fi
    done < <(find -L "$dir" -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.jpg' \
        -o -iname '*.jpeg' -o -iname '*.webp' -o -iname '*.gif' \) -print0 2> /dev/null |
        sort -z)
    if (( ${#images[@]} == 0 )); then
        notify-send -a wallpaper 'No wallpapers' "Put some images in ${dir/#"$HOME"/\~}" || true
        exit 1
    fi
}

current() {
    if [[ -f $state ]]; then
        cat -- "$state"
    fi
}

show() {
    local image=$1
    shift
    awww img "$@" "$image"
    mkdir -p "${state%/*}"
    printf '%s\n' "$image" > "$state"
}

step() {
    load
    local now index=-1 i count=${#images[@]}
    now=$(current)
    for i in "${!images[@]}"; do
        if [[ ${images[i]} == "$now" ]]; then
            index=$i
            break
        fi
    done
    if (( index < 0 )); then
        # The current wallpaper is not in the folder: start from one end.
        if (( $1 > 0 )); then index=-1; else index=$count; fi
    fi
    show "${images[(index + $1 + count) % count]}" "${transition[@]}"
}

pick() {
    load
    local image choice
    choice=$(for image in "${images[@]}"; do
            printf '%s\0icon\x1f%s\n' "${image##*/}" "$image"
        done | rofi -dmenu -i -no-custom -show-icons -format i -p wallpaper \
            -theme-str 'element-icon { size: 64px; } listview { lines: 5; }') || exit 0
    [[ $choice =~ ^[0-9]+$ ]] && (( choice < ${#images[@]} )) || exit 0
    show "${images[choice]}" "${transition[@]}"
}

restore() {
    # awww-daemon starts together with this service: wait for it (max 10 s).
    local _ image
    for _ in {1..100}; do
        awww query > /dev/null 2>&1 && break
        sleep 0.1
    done
    image=$(current)
    if [[ -z $image || ! -f $image ]]; then
        image=${WALLPAPER_DEFAULT:?WALLPAPER_DEFAULT not set}
    fi
    awww img --transition-type none "$image"
}

case ${1:-} in
    next) step 1 ;;
    prev) step -1 ;;
    pick) pick ;;
    restore) restore ;;
    *)
        printf 'usage: %s next|prev|pick|restore\n' "${0##*/}" >&2
        exit 2
        ;;
esac
