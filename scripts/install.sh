#!/bin/sh
# Installs or updates Buildyard for macOS and Linux:
#   curl -fsSL https://gothammm.github.io/buildyard/install.sh | sh
# It goes to ~/.local/bin, or to the folder that BUILDYARD_BIN names.
# To make a Linux machine a server with a runner, name the command that comes next. It goes to /usr/local/bin then:
#   curl -fsSL https://gothammm.github.io/buildyard/install.sh | sudo sh -s -- setup --domain ci.example.com
set -eu
from="${BUILDYARD_FROM:-https://github.com/gothammm/buildyard/releases/latest/download}"
if [ $# -gt 0 ]; then to="${BUILDYARD_BIN:-/usr/local/bin}"; else to="${BUILDYARD_BIN:-$HOME/.local/bin}"; fi
if [ -t 2 ]; then bar=--progress-bar; else bar=-sS; fi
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
curl -fL "$bar" "$from/$name" -o "$new/$name"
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
if [ $# -gt 0 ]; then
  rm -rf "$new"
  trap - EXIT INT TERM
  # This script comes through a pipe, so questions need the terminal.
  if (: < /dev/tty) 2> /dev/null; then exec "$to/buildyard" "$@" < /dev/tty; fi
  exec "$to/buildyard" "$@"
fi
first="$(command -v buildyard || true)"
if [ -n "$first" ] && [ "$first" != "$to/buildyard" ]; then echo "The shell still finds another one first: $first"; fi
case ":$PATH:" in *":$to:"*) ;; *) echo "Add it to your PATH: export PATH=\"$to:\$PATH\"" ;; esac
