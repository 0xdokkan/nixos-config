#!/usr/bin/env bash
# Brings home/codex-alpha.json to the Codex release published last on
# GitHub (alpha or stable) that already has the Linux package uploaded.
# nixup (all and ai) runs it from the root of the repository, after
# `nix flake update`. The tests use this same script with simulated curl
# and nix (tests/codex-alpha.py).
set -euo pipefail

pin=${CODEX_ALPHA_PIN:-home/codex-alpha.json}
api=${CODEX_ALPHA_API:-https://api.github.com/repos/openai/codex/releases?per_page=30}
asset=codex-package-x86_64-unknown-linux-musl.tar.gz

die() {
    printf 'codex-alpha: %s\n' "$*" >&2
    exit 1
}

[[ -f "$pin" ]] || die "$pin not found (run this from the root of the repository)."
current=$(jq -er '.version' "$pin") || die "$pin has no valid version."

releases=$(curl -fsSL --retry 3 -H 'Accept: application/vnd.github+json' "$api") \
    || die 'cannot read the releases from GitHub.'

# Codex releases have the tag rust-v<version>; rusty-v8-* are other
# artefacts. A freshly published alpha may not have the package yet:
# in that case the previous one counts.
# shellcheck disable=SC2016  # the variables are jq's, not the shell's
latest=$(jq -ec --arg asset "$asset" '
    [ .[]
      | select((.draft | not) and (.tag_name | test("^rust-v[0-9]")))
      | . as $release
      | (.assets[] | select(.name == $asset and .state == "uploaded")) as $file
      | { published: $release.published_at,
          version: ($release.tag_name | ltrimstr("rust-v")),
          url: $file.browser_download_url } ]
    | sort_by(.published) | last
    | select(. != null)' <<<"$releases") \
    || die "no release with $asset."
version=$(jq -er '.version' <<<"$latest")
url=$(jq -er '.url' <<<"$latest")

if [[ "$version" == "$current" ]]; then
    printf 'Codex: already at %s.\n' "$current"
    exit 0
fi

printf "Codex: %s → %s (downloading the package to compute its hash)\n" "$current" "$version"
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
