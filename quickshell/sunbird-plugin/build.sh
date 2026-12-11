#!/bin/sh
# Builds island-ring.wasm into ./out. Install it in Discord: Settings -> Sunbird -> Plugins.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
[ -s "$HOME/.local/state/quickshell/discord-island-token" ] || {
   echo "missing ~/.local/state/quickshell/discord-island-token" >&2; exit 1; }
mkdir -p "$here/out"
WASM_OPT="${WASM_OPT:-$(command -v wasm-opt || echo "$here/tools/wasm-opt")}" \
CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-4}" \
   nice -n 10 "$HOME/.cargo/bin/plugin-pack" "$here/island-ring" --out "$here/out"
