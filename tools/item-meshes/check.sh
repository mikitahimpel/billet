#!/bin/bash
# Reads every piece's model as the cat-motion harness does and checks it against the room's rules:
# tools/item-meshes/check.sh [item ...]. Takes the Mac's build lock for the build and the run.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
build="$HOME/Library/Caches/item-meshes/build"
lock="$HOME/.billet-manager/build.lock"
release() { if [ "$(cat "$lock" 2>/dev/null)" = "$$" ]; then rm -f "$lock"; fi; }
if [ -x "$HOME/.billet-manager/bin/lockq-wait" ]; then
  "$HOME/.billet-manager/bin/lockq-wait" $$ item-meshes
  trap release EXIT
fi
swift build -c release --package-path "$here" --scratch-path "$build" 2>&1 | grep -E "error|Build complete" | sort -u
"$(swift build -c release --package-path "$here" --scratch-path "$build" --show-bin-path)/item-meshes" "$@"
