# fastfetch with a spinning 3D NixOS snowflake (see home/fastfetch-spin.nix).
# With no arguments, in a terminal: the logo does two turns next to the info
# and stops facing you; any key jumps to the last frame.
# With arguments, in a pipe or with FASTFETCH_SPIN=off: plain fastfetch,
# with the same snowflake as a static logo (dotfiles/fastfetch/config.jsonc).
# FASTFETCH_SPIN=loop: it spins until you press a key.
#
# Variables set by the package: SPIN_REAL, SPIN_FRAMES, SPIN_SCHEDULE,
# SPIN_WIDTH, SPIN_HEIGHT, SPIN_COUNT, SPIN_PAD_TOP/LEFT/RIGHT.

mode=${FASTFETCH_SPIN:-on}
if (( $# > 0 )) || [[ $mode == off || ! -t 0 || ! -t 1 || ${TERM:-dumb} == dumb ]]; then
    exec "$SPIN_REAL" "$@"
fi

# The info is that of the user's config, just without the logo. The
# sequences fastfetch uses for wrap and cursor are handled by this script.
info_raw=$("$SPIN_REAL" --logo none --pipe false) || exec "$SPIN_REAL"
for code in $'\e[?7l' $'\e[?7h' $'\e[?25l' $'\e[?25h'; do
    info_raw=${info_raw//"$code"/}
done
# The last newline may precede a code just removed: no empty lines.
while [[ $info_raw == *$'\n' ]]; do
    info_raw=${info_raw%$'\n'}
done
mapfile -t info <<< "$info_raw"
mapfile -t frames < "$SPIN_FRAMES"
mapfile -t schedule < "$SPIN_SCHEDULE"

rows=$(( SPIN_PAD_TOP + SPIN_HEIGHT ))
(( ${#info[@]} > rows )) && rows=${#info[@]}
printf -v blank '%*s' "$SPIN_WIDTH" ''
printf -v left '%*s' "$SPIN_PAD_LEFT" ''
printf -v gap '%*s' "$SPIN_PAD_RIGHT" ''

# All the lines: logo (frame $1) and info, as fastfetch prints them.
print_all() {
    local base=$(( $1 * SPIN_HEIGHT )) r i logo out=''
    for (( r = 0; r < rows; r++ )); do
        i=$(( r - SPIN_PAD_TOP ))
        if (( i >= 0 && i < SPIN_HEIGHT )); then
            logo=${frames[base + i]}
        else
            logo=$blank
        fi
        out+="$left$logo$gap${info[r]:-}"$'\n'
    done
    printf '%s' "$out"
}

# From the bottom of the output it rewrites only the logo and goes back to
# the bottom. Frames are exactly SPIN_WIDTH wide: they cover the previous
# one without erasing.
redraw() {
    local base=$(( $1 * SPIN_HEIGHT )) i below out
    out=$'\e['"$(( rows - SPIN_PAD_TOP ))A"
    for (( i = 0; i < SPIN_HEIGHT; i++ )); do
        out+=$'\e['"$(( SPIN_PAD_LEFT + 1 ))G${frames[base + i]}"$'\n'
    done
    below=$(( rows - SPIN_PAD_TOP - SPIN_HEIGHT ))
    (( below > 0 )) && out+=$'\e['"${below}B"
    printf '%s' "$out"
}

# Without autowrap (like fastfetch) long lines are cut instead of
# wrapping, so the number of lines on the screen stays `rows`.
size=$(stty size 2>/dev/null) || size='0 0'
if (( ${size%% *} <= rows )); then
    # Terminal too short to move back up to the logo: no animation.
    printf '\e[?7l'
    print_all 0
    printf '\e[?7h'
    exit 0
fi

saved=$(stty -g)
trap 'stty "$saved"; printf "\e[?25h\e[?7h"' EXIT
interrupted=0
trap 'interrupted=1' INT TERM
stty -echo -icanon
printf '\e[?7l\e[?25l'
print_all "${schedule[0]}"

# Each wait for a key also sets the pace of the frames (30 per second).
frame=0
tick=1
while (( ! interrupted )); do
    if read -rn1 -t 0.033 _; then
        break
    fi
    if [[ $mode == loop ]]; then
        frame=$(( (frame + 2) % SPIN_COUNT ))
    elif (( tick < ${#schedule[@]} )); then
        frame=${schedule[tick]}
        tick=$(( tick + 1 ))
    else
        break
    fi
    redraw "$frame"
done
# Drops the rest of a multi-byte key (arrows, F1...) before the shell gets it.
while read -rn1 -t 0.01 _; do :; done
redraw 0
(( interrupted )) && exit 130
exit 0
