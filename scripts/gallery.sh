#!/bin/bash
# The design gallery (apps/ios/OurioTests/Gallery) on an iOS Simulator: every design component and the
# key screens at the SE and Pro Max sizes and the largest text size, against the WebP references in
# packages/ios/design/Tests/Gallery/References. One build, one test run.
#
#   scripts/gallery.sh            compare
#   scripts/gallery.sh --record   draw the pages again and keep them as the new references
#
# Runs under ~/.billet-manager/build.lock, taken through the lockq-wait queue, with its own Simulator,
# which it shuts down after.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

gallery=packages/ios/design/Tests/Gallery
derived=${GALLERY_DERIVED_DATA:-$HOME/Library/Developer/Xcode/DerivedData/billet-gallery}
device_name=billet-gallery
runtime=com.apple.CoreSimulator.SimRuntime.iOS-27-2
lock=~/.billet-manager/build.lock

udid=$(xcrun simctl list devices available -j |
  jq -r --arg name "$device_name" --arg runtime "$runtime" '.devices[$runtime][]? | select(.name == $name) | .udid' |
  head -1)
if [[ -z $udid ]]; then
  udid=$(xcrun simctl create "$device_name" com.apple.CoreSimulator.SimDeviceType.iPhone-17 "$runtime")
fi

if [[ ${1:-} == --record ]]; then
  rm -rf "$gallery/Recorded"
fi

# The Simulator is shared by every worktree's gallery run, so it is shut down only by the run that
# holds the lock, and the lock file is removed only when it still names this script.
holding=0
release() {
  ((holding)) || return 0
  xcrun simctl shutdown "$udid" 2>/dev/null || true
  [[ $(tr -dc 0-9 <"$lock" 2>/dev/null) == "$$" ]] && rm -f "$lock"
}
trap release EXIT
trap 'exit 130' INT TERM

# The machine's build queue: first come, first served, once the 1-minute load is under 40. It takes
# the lock for this script's pid and prints the queue position while it waits.
lockq=~/.billet-manager/bin/lockq-wait
[[ -x $lockq ]] || { echo "gallery: $lockq is missing; see ~/.billet-manager/bin/README-lockq.md" >&2; exit 1; }
"$lockq" $$ "gallery $(basename "$PWD")"
holding=1

(cd apps/ios && xcodegen generate --quiet)
# The tests find the references through BILLET_REPO: with the shared compilation cache their
# `#filePath` can name another checkout, and drawings would be recorded there.
xcode() {
  TEST_RUNNER_BILLET_REPO=$PWD perl -e 'alarm shift; exec @ARGV' 900 xcodebuild "$@" -quiet \
    -project apps/ios/Billet.xcodeproj \
    -scheme Billet -destination "id=$udid" -derivedDataPath "$derived" CODE_SIGNING_ALLOWED=NO
}
status=0
xcode build-for-testing
xcode test-without-building -only-testing:OurioTests/GalleryTests || status=$?

if [[ ${1:-} == --record ]]; then
  if [[ ! -d $gallery/Recorded ]] && ((status != 0)); then
    echo "gallery: the run failed and recorded nothing in $gallery/Recorded; see the test output" >&2
    exit "$status"
  fi
  mkdir -p "$gallery/References"
  for png in "$gallery"/Recorded/*.png; do
    [[ -e $png ]] || continue
    cwebp -quiet -lossless -exact -z 9 -metadata icc "$png" -o "$gallery/References/$(basename "${png%.png}").webp"
  done
  rm -rf "$gallery/Recorded"
  echo "References written to $gallery/References; run scripts/gallery.sh to compare."
  exit 0
fi
exit $status
