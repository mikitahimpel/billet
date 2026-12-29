#!/bin/bash
# Builds the kitchen's art in Blender through Baku and packs it into the app:
#   nix develop -c tools/kitchen-art/run.sh [foods|tools|dishes|appliances|garnish ...]
#     [--only <id,id>] [--no-pack]
# Sculta writes the appliances' hard parts first; Blender builds, bakes (Cycles, Metal) and
# exports every piece; pack.sh turns the layers into Resources/Kitchen/Kitchen_*.usdz, and the
# appliances' and dishes' pictures become the Shop's and the recipe book's Kitchen_<id>.webp
# (cwebp comes from the flake).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/../.." && pwd)"
work="${KITCHEN_ART_WORK:-$HOME/Library/Caches/billet-kitchen-art/build}"
dest="$repo/apps/ios/Nooki/Resources/Kitchen"
kinds=()
only=""
pack=1
while [ $# -gt 0 ]; do
  case "$1" in
    --only) only="$2"; shift 2 ;;
    --no-pack) pack=0; shift ;;
    *) kinds+=("$1"); shift ;;
  esac
done
if [ ${#kinds[@]} -eq 0 ]; then kinds=(appliances furniture tools foods dishes garnish); fi
mkdir -p "$work/usd/textures" "$work/look" "$work/sculta" "$work/icons"
for part in oven blender mixer hob \
  furniture-island furniture-table furniture-chair furniture-stool furniture-shelf; do
  sculta eval --strict --scene --out "$work/sculta/$part.glb" \
    < "$here/sculta/$part.sculta" > /dev/null
done
session="kitchen-art-$$"
trap 'ba --session "$session" session.shutdown > /dev/null 2>&1 || true' EXIT
for kind in "${kinds[@]}"; do
  params="{\"out\":\"$work\",\"sculta\":\"$work/sculta\",\"kind\":\"$kind\""
  if [ -n "$only" ]; then params="$params,\"only\":\"$only\""; fi
  params="$params}"
  ba --session "$session" script --timeout_ms 3600000 --root "$here/blender" \
    --module_paths "$here/blender" --params "$params" "$here/blender/build.js" | python3 -c '
import json, sys
d = json.load(sys.stdin)
if "error" in d:
    print(json.dumps(d["error"])[:2000], file=sys.stderr)
    sys.exit(1)
for row in d["result"]["report"]:
    print(row["file"] + ": " + str(row["tris"]) + " tris, parts " + " ".join(row["parts"]))
'
done
if [ "$pack" = 1 ]; then
  "$here/pack.sh" "$work" "$dest"
  for png in "$work"/icons/*.png; do
    cwebp -quiet -q 82 -alpha_q 92 -m 6 "$png" -o "$dest/$(basename "$png" .png).webp"
  done
fi
