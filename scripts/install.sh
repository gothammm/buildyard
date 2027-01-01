#!/bin/sh
# Installs or updates Buildyard for macOS and Linux:
#   curl -fsSL https://gothammm.github.io/buildyard/install.sh | sh
# It goes to ~/.local/bin, or to the folder that BUILDYARD_BIN names.
set -eu
from="${BUILDYARD_FROM:-https://github.com/gothammm/buildyard/releases/latest/download}"
to="${BUILDYARD_BIN:-$HOME/.local/bin}"
case "$(uname -sm)" in
  "Darwin arm64") name=buildyard-macos-arm64 ;;
  "Linux x86_64") name=buildyard-linux-x86_64 ;;
  "Linux aarch64" | "Linux arm64") name=buildyard-linux-arm64 ;;
  *) echo "There is no Buildyard release for $(uname -sm), only for macOS on Apple silicon and Linux on x86-64 and arm64. You can build it from source: https://github.com/gothammm/buildyard" >&2; exit 1 ;;
esac
mkdir -p "$to"
to="$(cd "$to" && pwd)"
if [ -d "$to/buildyard" ]; then echo "$to/buildyard is a folder. Name another place with BUILDYARD_BIN." >&2; exit 1; fi
# In the same folder, so that the last step is one rename.
new="$(mktemp -d "$to/.buildyard.XXXXXX")"
trap 'rm -rf "$new"' EXIT
trap 'exit 130' INT TERM
echo "Downloading $name"
curl -fL --progress-bar "$from/$name" -o "$new/$name"
curl -fsSL "$from/SHA256SUMS" -o "$new/SHA256SUMS"
(
  cd "$new"
  grep " $name\$" SHA256SUMS > sum
  if command -v sha256sum > /dev/null; then sha256sum -c sum; else shasum -a 256 -c sum; fi
) > /dev/null 2>&1 || { echo "The checksum of the download is wrong, so nothing was installed. Try again." >&2; exit 1; }
chmod 755 "$new/$name"
version="$("$new/$name" --version)" || { echo "The program does not run on this computer, so nothing was installed." >&2; exit 1; }
mv -f "$new/$name" "$to/buildyard"
echo "Installed $version in $to."
first="$(command -v buildyard || true)"
if [ -n "$first" ] && [ "$first" != "$to/buildyard" ]; then echo "The shell still finds another one first: $first"; fi
case ":$PATH:" in *":$to:"*) ;; *) echo "Add it to your PATH: export PATH=\"$to:\$PATH\"" ;; esac
