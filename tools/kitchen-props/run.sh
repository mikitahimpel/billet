#!/bin/bash
# Contact sheets of every kitchen prop, food state and dish, from the app's own builders:
# tools/kitchen-props/run.sh <out-dir> [props|foods|dishes|kitchen ...] [--tile <px>]. Takes the Mac's build lock.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
build="$HOME/Library/Caches/kitchen-props/build"
lock="$HOME/.billet-manager/build.lock"
release() { if [ "$(cat "$lock" 2>/dev/null)" = "$$" ]; then rm -f "$lock"; fi; }
if [ -x "$HOME/.billet-manager/bin/lockq-wait" ]; then
  "$HOME/.billet-manager/bin/lockq-wait" $$ kitchen-props
  trap release EXIT
fi
swift build -c release --package-path "$here" --scratch-path "$build" 2>&1 | grep -E "error|warning: unre|Build complete" | sort -u
"$(swift build -c release --package-path "$here" --scratch-path "$build" --show-bin-path)/kitchen-props" "$@"
