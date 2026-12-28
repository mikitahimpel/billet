#!/bin/bash
# Prints the UDID of the Simulator the app's tests run on: an iPhone of the newest plain iOS runtime, the
# reference model when there is one, else the first. A device-specific runtime
# (com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4) is left out: its iPhones, such as a resizable-scene
# one, lay screens out unlike any phone the references were drawn on. Used by the iOS workflow and
# scripts/checks.sh (nix run .#test-ios), so a local run picks what CI picks. Prints nothing when there is none.
set -euo pipefail

# The Gallery's references (packages/ios/design/Tests/Gallery/References) are drawn on this model, the first
# iPhone of the xcode-27 runner. Another model has other safe areas, which move every screen 16–30 pt.
reference_model=com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro-Max

iphones=$(xcrun simctl list -j devices available | jq -c '.devices | to_entries
  | map(select((.key | test("\\.iOS-[0-9]+(-[0-9]+)*$")) and (.value | length > 0)))
  | sort_by(.key | capture("\\.iOS-(?<v>[0-9-]+)$").v | split("-") | map(tonumber) | .[:2])
  | last // empty
  | [.value[] | select(.name | startswith("iPhone"))]')

reference=$(jq -r --arg model "$reference_model" \
  'map(select(.deviceTypeIdentifier == $model)) | first | .udid // empty' <<<"${iphones:-[]}")
first=$(jq -r 'first | .udid // empty' <<<"${iphones:-[]}")
udid=${reference:-$first}

if [[ -n $udid && -z $reference ]]; then
  echo "pick-simulator: no iPhone 18 Pro Max, so the Gallery's screens won't match; make one with" >&2
  echo "  xcrun simctl create 'iPhone 18 Pro Max' iPhone-18-Pro-Max <newest iOS runtime>" >&2
fi
if [[ -n $udid ]]; then echo "$udid"; fi
