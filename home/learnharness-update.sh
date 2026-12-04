#!/usr/bin/env bash
# Brings home/learnharness.json to the latest stable LearnHarness release
# on GitHub that already has the Linux AppImage uploaded. nixup (all and
# ai) runs it from the root of the repository, after `nix flake update`.
# The tests use this same script with simulated curl and nix
# (tests/learnharness.py).
set -euo pipefail

pin=${LEARNHARNESS_PIN:-home/learnharness.json}
api=${LEARNHARNESS_API:-https://api.github.com/repos/amosblomqvist/learnharness/releases?per_page=30}

die() {
    printf 'learnharness: %s\n' "$*" >&2
    exit 1
}

[[ -f "$pin" ]] || die "$pin not found (run this from the root of the repository)."
current=$(jq -er '.version' "$pin") || die "$pin has no valid version."

releases=$(curl -fsSL --retry 3 -H 'Accept: application/vnd.github+json' "$api") \
    || die 'cannot read the releases from GitHub.'

# Tags are v<version> and the AppImage is LearnHarness-<version>-x86_64.AppImage.
# Stable only: no drafts, no prereleases. A release whose AppImage is still
# uploading does not count yet: the previous one stays.
# shellcheck disable=SC2016  # the variables are jq's, not the shell's
latest=$(jq -ec '
    [ .[]
      | select((.draft | not) and (.prerelease | not) and (.tag_name | test("^v[0-9]")))
      | . as $release
      | ($release.tag_name | ltrimstr("v")) as $version
      | (.assets[]
         | select(.name == "LearnHarness-\($version)-x86_64.AppImage" and .state == "uploaded")) as $file
      | { published: $release.published_at,
          version: $version,
          url: $file.browser_download_url } ]
    | sort_by(.published) | last
    | select(. != null)' <<<"$releases") \
    || die 'no stable release with the x86_64 AppImage.'
version=$(jq -er '.version' <<<"$latest")
url=$(jq -er '.url' <<<"$latest")

if [[ "$version" == "$current" ]]; then
    printf 'LearnHarness: already at %s.\n' "$current"
    exit 0
fi

printf "LearnHarness: %s → %s (downloading the AppImage to compute its hash)\n" "$current" "$version"
hash=$(nix store prefetch-file --json --hash-type sha256 "$url" | jq -er '.hash') \
    || die "download of $url failed: pin unchanged."

# Atomic write: an error halfway through does not leave a broken pin.
tmp=$(mktemp "$pin.XXXXXX")
trap 'rm -f -- "$tmp"' EXIT
chmod 644 -- "$tmp"
jq -n --arg version "$version" --arg url "$url" --arg hash "$hash" \
    '{ version: $version, url: $url, hash: $hash }' > "$tmp"
mv -- "$tmp" "$pin"
trap - EXIT
