#!/bin/bash
# Once per Mac: signs Warmbuild in (a GitHub device code to enter in a browser) and starts it for
# this repository, so local builds read what CI compiled on main. Run as `nix run .#warmbuild-setup`,
# which puts the flake's warmbuild first on PATH.
set -euo pipefail

config=$HOME/.warmbuild/config.json

# The flake pins one release for every Mac; a self-update would move this Mac off it. Kept with
# whatever else the file holds.
pin_the_flakes_release() {
  mkdir -p "$(dirname "$config")"
  local current='{}'
  if [[ -s $config ]]; then
    current=$(cat "$config")
  fi
  jq '.autoUpdate = false' <<<"$current" >"$config.new"
  mv "$config.new" "$config"
}

cd "$(git rev-parse --show-toplevel)"
pin_the_flakes_release
warmbuild login
warmbuild start
# `start` may write the file afresh.
pin_the_flakes_release
warmbuild status
