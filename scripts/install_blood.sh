#!/bin/sh
# Installs the pinned Blood toolchain on a Linux CI runner.
set -eu
version=0.0.28
# The install script at that version's tag, and the archives it downloads.
installer_sha256=29e42b571c5a519500dd65a94a285d20ade25f9a953f78c935f139309b526251
case "$(uname -sm)" in
  "Linux x86_64") archive_sha256=6722f48ec0407017595c0539682077132385607710f1657e3766884a6483365b ;;
  "Linux aarch64") archive_sha256=657610f36a2c0b04148a651f2f1308f58ef304e11f2991a4b7e0ad2207db1bce ;;
  *) echo "no pinned toolchain for $(uname -sm)" >&2; exit 1 ;;
esac

cd "$RUNNER_TEMP"
curl -fsSL --retry 5 --retry-all-errors -o install-blood.sh "https://github.com/anomalyco/blood/raw/v$version/tools/install/install.sh"
echo "$installer_sha256  install-blood.sh" | sha256sum -c -
# The script checks the archive against the release's SHA256SUMS.txt.
sh install-blood.sh --version "$version"
# It records the checksum of what it installed. Compare that with the one pinned here.
test "$(cat "$HOME/.blood/toolchains/v$version/.archive-sha256")" = "$archive_sha256"
echo "$HOME/.blood/bin" >> "$GITHUB_PATH"
