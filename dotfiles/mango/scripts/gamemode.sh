#!/usr/bin/env bash
# Mod+Alt+G: game mode. mango loads gaming.conf, which includes
# config.conf and removes gaps, animations, blur and shadows; pressing
# again returns to config.conf. The files live in the store (read-only):
# they are not copied, mango is told which one to load with
# `mmsg dispatch load_config_file,FILE`.
#
# The state is per mango instance (hash of MANGO_INSTANCE_SIGNATURE) in
# $XDG_RUNTIME_DIR, so a new login starts again from the normal config.
# flock queues two presses in quick succession. If mango does not accept
# the command the state does not change; if the notification daemon is
# missing the switch still stands. Mod+Shift+C reloads the active
# config, whichever of the two it is.
set -euo pipefail

if [[ -z ${XDG_RUNTIME_DIR:-} || -z ${MANGO_INSTANCE_SIGNATURE:-} ]]; then
    echo 'gamemode: needs XDG_RUNTIME_DIR and MANGO_INSTANCE_SIGNATURE from the mango session' >&2
    exit 1
fi
if [[ ! -d $XDG_RUNTIME_DIR || ! -w $XDG_RUNTIME_DIR ]]; then
    echo 'gamemode: XDG_RUNTIME_DIR is not a writable directory' >&2
    exit 1
fi

dir=${XDG_CONFIG_HOME:-$HOME/.config}/mango
session=$(printf '%s' "$MANGO_INSTANCE_SIGNATURE" | sha256sum | cut -d ' ' -f 1)
state_dir=$XDG_RUNTIME_DIR/mango-gamemode
state=$state_dir/$session.state

umask 077
mkdir -p "$state_dir"
exec 9> "$state.lock"
flock -x 9

current=normal
if [[ -f $state ]]; then
    current=$(< "$state")
fi

case $current in
    normal)
        next=gaming
        file=$dir/gaming.conf
        message='ON — no gaps, animations, blur or shadows'
        ;;
    gaming)
        next=normal
        file=$dir/config.conf
        message='OFF — normal config restored'
        ;;
    *)
        echo "gamemode: invalid state in $state" >&2
        exit 1
        ;;
esac

# mango splits arguments on commas; and with a file that does not exist
# it would start again from its defaults, with none of our keybindings.
if [[ $file == *,* || ! -r $file ]]; then
    echo "gamemode: config not usable: $file" >&2
    exit 1
fi

if ! reply=$(mmsg dispatch "load_config_file,$file") || [[ $reply != *'"success":true'* ]]; then
    echo 'gamemode: mango did not load the config; previous state kept' >&2
    notify-send -a mango 'Game mode' 'Config switch failed (see the journal)' || true
    exit 1
fi

printf '%s\n' "$next" > "$state"
notify-send -a mango 'Game mode' "$message" || true
