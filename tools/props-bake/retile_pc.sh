#!/usr/bin/env bash
# Shop tiles again from the dense meshes with a sharper colour bake: remesh at <px> into remeshed-hi, orient into
# final-hi, render 1024 px tiles into render-hi. The shipped USDZ keep their 512 px textures; only the pictures change.
# usage: ./retile_pc.sh <px> <items file>...   (items: <id>=<name>:<yaw>:<floor|wall> per line, as items1.txt)
set -euo pipefail
cd ~/billet-gpu/props-build
BL=~/billet-gpu/blender-app/blender-billet
LOCK=~/billet-gpu/.klein.lock
PX=$1; shift
spec() { .venv/bin/python -c "import json; s=json.load(open('specs.json'))['$1']; print(s['tris'], s['fit'], s['size'], s.get('yaw', 0), s['mount'])"; }
items=$(cat "$@")
for line in $items; do
  n=${line#*=}; n=${n%%:*}
  [ -f remeshed-hi/$n.png ] && continue
  read -r tris fit size yaw mount < <(spec $n)
  flock $LOCK $BL -b --factory-startup -t 4 --python-exit-code 1 -P scripts/remesh_prop.py -- dense/$n/$n.glb \
    remeshed-hi $n $tris $fit $size $yaw $PX 0 $mount 2>&1 | grep -E "REMESHED|Error" || echo "FAIL $n"
done
.venv/bin/python scripts/prep_obj.py remeshed-hi final-hi $items
ids=$(for line in $items; do echo ${line%%=*}; done)
flock $LOCK $BL -b --factory-startup -P scripts/render_props.py -- tile final-hi render-hi $ids 2>&1 | grep -iE "error|Traceback" || true
