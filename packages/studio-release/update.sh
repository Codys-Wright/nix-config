#!/usr/bin/env bash
# Point packages/studio-release at a Studio release: rewrite source.json
# from the release's SHA256SUMS, so nothing is downloaded but that file.
#
#   packages/studio-release/update.sh                  the newest release
#   packages/studio-release/update.sh studio-v26.11.7  a given tag
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="FastTrackStudios/studio"

tag="${1:-$(gh release view -R "$repo" --json tagName --jq .tagName)}"
sums="$(curl -fsSL "https://github.com/$repo/releases/download/$tag/SHA256SUMS")"
version="$(grep -oE 'Studio-[0-9]+\.[0-9]+\.[0-9]+-linux-x86_64\.AppImage' <<<"$sums" | head -1 | sed -E 's/^Studio-([0-9.]+)-.*/\1/')"
[ -n "$version" ] || { echo "no Linux AppImage in $tag's SHA256SUMS" >&2; exit 1; }
hex="$(grep -E "[ /*]Studio-$version-linux-x86_64\.AppImage\$" <<<"$sums" | awk '{print $1}')"
[ "${#hex}" -eq 64 ] || { echo "no sha256 for the AppImage in $tag's SHA256SUMS" >&2; exit 1; }

jq -n --arg tag "$tag" --arg version "$version" \
    --arg hash "$(nix hash convert --hash-algo sha256 --to sri "$hex")" \
    '{tag: $tag, version: $version, hash: $hash}' >"$here/source.json"
echo "studio-release: $version ($tag)"
