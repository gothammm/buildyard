#!/bin/sh
# Tries a built executable without Docker or a network: try.sh FILE
set -eu
case "$1" in /*) one="$1" ;; *) one="$PWD/$1" ;; esac
at="$(mktemp -d)"
trap 'rm -rf "$at"' EXIT
cd "$at"
"$one" --version | grep -q '^buildyard [0-9]'
if command -v git > /dev/null; then
  git init -q .
  mkdir .buildyard
  printf 'image: alpine\nsteps:\n  - key: a\n    run: make\n' > .buildyard/pipeline.yml
  "$one" validate
  printf 'image: alpine\nsteps:\n  - kex: a\n' > .buildyard/pipeline.yml
  if "$one" validate > /dev/null 2>&1; then echo "A wrong pipeline file was accepted." >&2; exit 1; fi
fi
# The database and the password hash.
echo 'a long password 1' | "$one" user add ada --stdin --data "$at/data" | grep -q 'ada can log in'
echo "$one runs"
