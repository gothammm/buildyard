#!/bin/sh
# Builds the program of the pages as WebAssembly, puts it with the other files of web/ into the source, and builds buildyard.
set -eu
cd "$(dirname "$0")"
blood build browser --release --target wasm32-unknown-unknown --emit cdylib -o web/page.wasm
blood run embed
blood build buildyard.main -o dist/buildyard "$@"
