#!/bin/bash
# The design gallery (apps/ios/OurioTests/Gallery) on an iOS Simulator: every design component and the
# key screens at the SE and Pro Max sizes and the largest text size, against the WebP references in
# packages/ios/design/Tests/Gallery/References. One build, one test run.
#
#   scripts/gallery.sh            compare
#   scripts/gallery.sh --record   draw the pages again and keep them as the new references
#
# Runs on a Simulator held from maitred, this Mac's lock daemon, for the whole run and given back on exit;
# `xcodebuild` on PATH is maitred's shim, which queues each build on maitred's xcodebuild lock.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

gallery=packages/ios/design/Tests/Gallery
# One DerivedData per worktree (AGENTS.md), so its Swift keys match the other builds of this checkout.
derived=${GALLERY_DERIVED_DATA:-$HOME/Library/Caches/billet-dd/$(basename "$PWD")}
task="gallery-$(basename "$PWD")"

if [[ ${1:-} == --record ]]; then
  rm -rf "$gallery/Recorded"
fi

holding=0
release() {
  ((holding)) || return 0
  maitred release ios-sim >/dev/null || true
}
trap release EXIT
trap 'exit 130' INT TERM

# Waits while the Mac's heavy slots are taken, then boots the slot's Simulator and names it in `handle`.
lease=$(maitred acquire ios-sim --task "$task" --json)
holding=1
udid=$(jq -r '.handle // empty' <<<"$lease")
[[ -n $udid ]] || { echo "gallery: maitred handed out no Simulator: $lease" >&2; exit 1; }
xcrun simctl bootstatus "$udid" -b >/dev/null

(cd apps/ios && xcodegen generate --quiet)
# The tests find the references through BILLET_REPO: with the shared compilation cache their
# `#filePath` can name another checkout, and drawings would be recorded there.
xcode() {
  TEST_RUNNER_BILLET_REPO=$PWD perl -e 'alarm shift; exec @ARGV' 1800 xcodebuild "$@" -quiet \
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
