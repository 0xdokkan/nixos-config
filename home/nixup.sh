#!/usr/bin/env bash
# The Nix wrapper sets the repository, host and current system. The tests
# use this same script with temporary paths and simulated Nix/sudo commands.
set -euo pipefail

usage() {
    printf '%s\n' \
        'Usage: nixup [all|ai|apply]' \
        '  all    update every input and the pins (Codex alpha, LearnHarness) (default), check and show the diff' \
        '  ai     update only the AI tools (llm-agents, Codex alpha, LearnHarness), check and show the diff' \
        '  apply  use the lock and the changes already present, without updating inputs' \
        'The system changes only after you confirm. No automatic pull, commit or push.'
}

die() {
    printf 'nixup: %s\n' "$*" >&2
    exit 1
}

mode=${1:-all}
[[ $# -le 1 ]] || { usage >&2; exit 2; }
case "$mode" in
    -h|--help) usage; exit 0 ;;
    all|ai|apply) ;;
    *) usage >&2; exit 2 ;;
esac

[[ $EUID -ne 0 ]] || die 'run it as your normal user, without sudo.'
: "${NIXUP_REPO:?repository not configured}"
: "${NIXUP_HOST:?host not configured}"
: "${NIXUP_SYSTEM:?current system not configured}"
: "${NIXUP_REBUILD:?nixos-rebuild not configured}"
[[ -x "$NIXUP_SYSTEM/bin/switch-to-configuration" ]] || die 'this command must be run on the installed NixOS system.'
[[ $(uname -n) == "$NIXUP_HOST" ]] || die "this host is not $NIXUP_HOST: nothing was done."
repo=$(realpath -e -- "$NIXUP_REPO")
[[ -d "$repo" ]] || die 'repository not found.'
cd -- "$repo"
[[ $(git rev-parse --show-toplevel) == "$repo" ]] || die 'the path must be the root of the Git repository.'
[[ -f flake.nix && -f flake.lock ]] || die 'flake.nix and flake.lock are needed in the repository.'
git ls-files --error-unmatch -- flake.nix flake.lock >/dev/null || die 'flake.nix and flake.lock must be tracked by Git.'

# Serialise the instances of the command on the same checkout. The lock file
# stays in .git; the process lock is released on exit.
exec 9> "$(git rev-parse --git-path nixup.lock)"
flock -n 9 || die 'another nixup is already working on this repository.'

[[ -z $(git ls-files --others --exclude-standard) ]] || die 'there are untracked files: check git status and add the ones that belong to the configuration with git add.'
if [[ "$mode" != apply && -n $(git status --porcelain) ]]; then
    die 'save/commit your changes before updating, or use nixup apply to check them as they are without updating the inputs.'
fi

workDir=$(mktemp -d -t nixup.XXXXXXXX)
cleanup() {
    # Only the links created by this run; do not delete store or user data.
    rm -f -- "$workDir/result"
    rmdir -- "$workDir"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# The files the update has changed. The checkout was clean until a moment
# ago, so they are all and only those touched by this command: changes
# made in the editor while check and build run do not end up among them.
updated=()
note_updated() {
    mapfile -t updated < <(git diff --name-only)
}

# A failed step leaves the system as it was, but the updated inputs stay
# in the repository. This is said at the bottom, where one looks after a
# screenful of Nix errors, together with the command to go back.
failed() {
    local status=$?
    {
        printf '\nnixup: %s (the details are above). The running system has not changed.\n' "$1"
        if (( ${#updated[@]} > 0 )); then
            printf '%s\n' 'The updates stay in the repository. To go back to how it was before:'
            printf '    git -C %q restore --' "$repo"
            printf ' %q' "${updated[@]}"
            printf '\n'
        fi
        printf '%s\n' 'After a fix: nixup apply (tries again without looking for more updates).'
    } >&2
    exit "$status"
}

printf 'Repository: %s\nHost: %s\nMode: %s\n' "$repo" "$NIXUP_HOST" "$mode"
printf '%s\n' 'The updated flake.lock (and pins) stay in the repository even if a step fails or you cancel.'
case "$mode" in
    all) nix flake update ;;
    ai) nix flake update llm-agents ;;
    apply) printf '%s\n' 'Using the inputs already locked, without looking for updates.' ;;
esac
# Codex alpha and LearnHarness are not flake inputs: their pins are updated
# by separate scripts, at the same time and with the same rules as the lock.
if [[ "$mode" != apply ]]; then
    note_updated
    if [[ -n "${NIXUP_PIN_UPDATE:-}" ]]; then
        "$NIXUP_PIN_UPDATE" || failed 'updating the pins (Codex alpha, LearnHarness) failed'
        note_updated
    fi
fi

# Check, build and activation must use the SAME immutable snapshot: an edit
# from the desktop/editor while you look at the diff must not silently
# change what will be applied after you confirm.
# `nix flake prefetch` copies it into the store and gives its path. Not `nix
# flake metadata`: since Nix 2.35 it only says which path it WOULD have,
# without creating it, and the test below stopped every nixup (November 2026).
# The nixup-snapshot check tries this command with the real Nix.
snapshot=$(nix flake prefetch --json --no-update-lock-file --no-write-lock-file . | jq -er '.storePath')
[[ "$snapshot" == /nix/store/* && -d "$snapshot" ]] || die 'Nix did not return a valid snapshot in the store.'
printf '\n%s\n' 'Checking the configuration...'
nix flake check --no-update-lock-file --no-write-lock-file "$snapshot" || failed 'check failed'
printf '\n%s\n' 'Building the candidate system (without activating it)...'
nix build --no-update-lock-file --no-write-lock-file --out-link "$workDir/result" \
    "$snapshot#nixosConfigurations.$NIXUP_HOST.config.system.build.toplevel" \
    || failed 'system build failed'
candidate=$(readlink -e -- "$workDir/result")
[[ -x "$candidate/bin/switch-to-configuration" ]] || die 'the result is not a NixOS system that can be activated.'
printf '\n%s\n' 'Differences from the running system:'
nvd diff "$NIXUP_SYSTEM" "$candidate"

printf '\nApply this system to %s? [y/N] ' "$NIXUP_HOST"
answer=
if ! IFS= read -r answer; then
    answer=
fi
case "${answer,,}" in
    s|si|sì|y|yes) ;;
    *)
        printf '\n%s\n' 'Cancelled: system unchanged. The lock stays available; you can try again with nixup apply.'
        exit 0
        ;;
esac

# --store-path avoids a second evaluation: what gets applied is exactly the
# closure just built and shown, not a new result resolved as root.
# --no-reexec also avoids the nixos-rebuild bootstrap: up to the nixpkgs of
# October 2026, without a --flake it looked for <nixpkgs/nixos> and
# <nixos-config> despite --store-path. Later versions no longer do; the flag
# stays: it costs nothing and makes clear there is nothing to re-evaluate here.
sudo "$NIXUP_REBUILD" switch --no-reexec --store-path "$candidate"
printf '\n%s\n' \
    'Configuration applied. Try it before you commit and push flake.lock.' \
    'If the kernel changed, a reboot is needed. No automatic reboot or garbage collection.'
