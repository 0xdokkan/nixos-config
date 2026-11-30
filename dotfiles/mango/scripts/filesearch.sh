#!/usr/bin/env bash
# Mod+Shift+E: finds files and folders in the home with fd and shows them
# in rofi; the chosen one opens with xdg-open (the default app for its
# type). The chosen text is never run as a command. Hidden and ignored
# files stay out (fd's default); no persistent index.
set -euo pipefail

[[ -n ${HOME:-} && -d $HOME ]] || { printf '%s\n' 'Home not available.' >&2; exit 1; }
choices=$(mktemp -t filesearch.XXXXXXXX)
trap 'rm -f -- "$choices"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# rofi -dmenu reads one entry per line, not NUL-separated: names with
# a newline are dropped instead of becoming separate entries. Spaces
# and metacharacters remain data.
fd --type f --type d --absolute-path --print0 . "$HOME" |
    while IFS= read -r -d '' candidate; do
        [[ $candidate != *$'\n'* && $candidate != *$'\r'* ]] || continue
        printf '%s\n' "$candidate"
    done > "$choices"

if selected=$(rofi -dmenu -i -no-custom -p file < "$choices"); then
    # To be safe, only an entry that really is in the list gets opened.
    [[ -n $selected && $selected != *$'\n'* && $selected != *$'\r'* ]] || exit 0
    grep -Fxq -- "$selected" "$choices" || exit 0
    [[ -e $selected ]] || exit 0
    xdg-open "$selected"
else
    result=$?
    [[ $result == 1 ]] && exit 0 # Esc: cancelled, that is fine.
    exit "$result"
fi
