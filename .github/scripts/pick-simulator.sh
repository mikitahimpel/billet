#!/bin/bash
# Prints the UDID of the Simulator the app's tests run on: the first available iPhone of the newest plain iOS
# runtime. A device-specific runtime (com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4) is left out: its
# iPhones, such as a resizable-scene one, lay screens out unlike any phone the references were drawn on. Used by
# the iOS workflow and scripts/checks.sh (nix run .#test-ios), so a local run picks what CI picks. Prints
# nothing when there is none.
set -euo pipefail

xcrun simctl list -j devices available | jq -r '.devices | to_entries
  | map(select((.key | test("\\.iOS-[0-9]+(-[0-9]+)*$")) and (.value | length > 0)))
  | sort_by(.key | capture("\\.iOS-(?<v>[0-9-]+)$").v | split("-") | map(tonumber) | .[:2])
  | last // empty
  | [.value[] | select(.name | startswith("iPhone"))] | first | .udid // empty'
