#!/bin/bash
# Plays every activity of the cat at every piece, in a fixed set of rooms, with Lively off and on a fixed seed,
# checks her skinned splats against the pieces' meshes, and writes the ranked report and the worst cases:
#   tools/cat-motion/sweep.sh <out-dir> [--quick] [--only <room name text>] [--worst <n>]
# CAT_BOXES=1 checks against boxes from the catalogue's sizes instead of the meshes.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="${1:?usage: sweep.sh <out-dir> [--quick] [--only <text>] [--worst <n>]}"
shift
"$here/run.sh" sweep "$out" "$@"
