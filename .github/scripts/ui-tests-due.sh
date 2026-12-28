#!/bin/bash
# Whether a scheduled run of the UI tests has anything new to test. Prints "true" when the iOS workflow's inputs
# on main changed since the commit the last finished scheduled run tested (or there is no such run), "false"
# otherwise. Needs the full history and GH_TOKEN with actions: read.
set -euo pipefail

# The workflow's path filter (ios.yml `paths`), without the Markdown exclusion: git diff reads it as pathspecs.
readonly INPUTS=(
  apps/ios
  packages/ios
  packages/contracts
  .xcode-version
  .swift-format
  .github/workflows/ios.yml
  .github/scripts/metal-toolchain.sh
  .github/scripts/install-xcodegen.sh
  .github/scripts/pick-simulator.sh
  .github/actions/nix-toolchain
  flake.nix
  flake.lock
  scripts/checks.sh
  packages/backend/flags/src/experiments.ts
  packages/backend/dates/src/date-catalog.json
  packages/backend/guess/src/question-catalog.json
)

# A cancelled run tested nothing. A run that found nothing new ends green on the commit it was given, which
# had no changes since the one before it, so it still marks what was tested.
last_tested() {
  gh run list --workflow ios.yml --branch main --event schedule --status completed --limit 50 \
    --json headSha,conclusion \
    --jq '[.[] | select(.conclusion == "success" or .conclusion == "failure")][0].headSha // ""'
}

changed_since() {
  local base=$1
  if ! git cat-file -e "$base^{commit}" 2>/dev/null; then
    return 0
  fi
  ! git diff --quiet "$base" HEAD -- "${INPUTS[@]}" ':!*.md'
}

base=$(last_tested)
if [ -z "$base" ] || changed_since "$base"; then
  echo true
else
  echo false
fi
