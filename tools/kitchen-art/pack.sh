#!/bin/bash
# Packs the USD layers the Blender bake wrote (<dir>/usd/Kitchen_<id>.usdc and textures/<id>.jpg)
# into the app's USDZ: the geometry is already y-up (bake.js turns it), so the stage is marked
# y-up, and each package is checked as an ARKit asset. tools/kitchen-art/pack.sh <dir> <dest>
set -euo pipefail
src="$1/usd"
dest="$2"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$dest"
for layer in "$src"/Kitchen_*.usdc; do
  name="$(basename "$layer" .usdc)"
  id="${name#Kitchen_}"
  rm -rf "${work:?}"/*
  usdcat "$layer" -o "$work/$name.usda"
  sed -e 's/upAxis = "Z"/upAxis = "Y"/' "$work/$name.usda" > "$work/$name.y.usda"
  mv "$work/$name.y.usda" "$work/$name.usda"
  mkdir -p "$work/textures"
  cp "$src/textures/$id.jpg" "$work/textures/$id.jpg"
  usdcat "$work/$name.usda" -o "$work/$name.usdc"
  rm "$work/$name.usda"
  (cd "$work" && usdzip --arkitAsset "$name.usdc" "$dest/$name.usdz" > /dev/null)
  if ! usdchecker --arkit "$dest/$name.usdz" > /dev/null 2>&1; then
    echo "usdchecker: $name" >&2
    usdchecker --arkit "$dest/$name.usdz" >&2 || true
  fi
  echo "$name $(($(wc -c < "$dest/$name.usdz") / 1024)) KB"
done
