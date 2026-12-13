#!/bin/bash
# Once per Mac: signs Warmbuild in (a GitHub device code to enter in a browser) and starts it for
# this repository, so local builds read what CI compiled on main. Run as `nix run .#warmbuild-setup`
# from any checkout of the repository; after the flake moves Warmbuild, run it again (only `start`
# does anything then). Run from the flake, start points ~/.warmbuild/bin at the store path and
# Warmbuild never updates itself.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
if ! warmbuild login --check; then
  warmbuild login
fi
# The fleet's zshenv already exports XCODE_XCCONFIG_FILE when the xcconfig exists.
warmbuild start --no-modify-profile
warmbuild status
