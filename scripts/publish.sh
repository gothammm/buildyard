#!/bin/sh
# Finishes a release on a Mac: adds the macOS executable, the installer and the checksums to the draft that release.yml made
# for the tag, and publishes it. First: raise VERSION in app/main.blood, commit, and push the tag.
set -eu
cd "$(dirname "$0")/.."
tag="v$(sed -n 's/^pub const VERSION: str = "\(.*\)"$/\1/p' app/main.blood)"
[ -z "$(git status --porcelain)" ] || { echo "There are changes that are not in a commit." >&2; exit 1; }
[ "$(git rev-parse HEAD)" = "$(git rev-parse "$tag^{commit}")" ] || { echo "Check out $tag first." >&2; exit 1; }
[ "$(gh release view "$tag" --json isDraft -q .isDraft)" = true ] || { echo "There is no draft for $tag. release.yml makes it." >&2; exit 1; }
rm -rf dist
sh scripts/release.sh
sh scripts/try.sh dist/buildyard-macos-arm64
gh release download "$tag" --dir dist --pattern 'buildyard-linux-*'
cp scripts/install.sh dist/
(cd dist && for name in macos-arm64 linux-x86_64 linux-arm64; do test -s "buildyard-$name"; done && shasum -a 256 buildyard-* > SHA256SUMS && cat SHA256SUMS)
gh release upload "$tag" --clobber dist/buildyard-macos-arm64 dist/install.sh dist/SHA256SUMS
gh release edit "$tag" --draft=false --latest
