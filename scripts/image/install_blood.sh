#!/bin/sh
# Installs the pinned Blood toolchain in the image.
set -eu
version=0.0.28
installer_sha256=29e42b571c5a519500dd65a94a285d20ade25f9a953f78c935f139309b526251
case "$(uname -m)" in
  x86_64) archive_sha256=6722f48ec0407017595c0539682077132385607710f1657e3766884a6483365b ;;
  aarch64) archive_sha256=657610f36a2c0b04148a651f2f1308f58ef304e11f2991a4b7e0ad2207db1bce ;;
  *) echo "no pinned toolchain for $(uname -m)" >&2; exit 1 ;;
esac
curl -fsSL --retry 5 -o /tmp/install.sh "https://github.com/anomalyco/blood/raw/v$version/tools/install/install.sh"
echo "$installer_sha256  /tmp/install.sh" | sha256sum -c -
sh /tmp/install.sh --version "$version"
test "$(cat "$HOME/.blood/toolchains/v$version/.archive-sha256")" = "$archive_sha256"
rm /tmp/install.sh
