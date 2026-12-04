#!/bin/bash
# The checks CI runs that need no Mac, one suite at a time. Run from the repo root, with the
# flake's tools:
#
#   nix run .#test-backend   pnpm install --frozen-lockfile, turbo lint typecheck test,
#                            format:check (Mac and Linux)
#   nix run .#test-swift     design rules, import rules, swift-format, `swift test` of the
#                            packages that build on Linux (Linux; on the Mac use pnpm ios:test)
#
# scripts/pc-test.sh runs the same commands on the PC. Exit 0 when every step passed, 1 when one
# failed, 2 on bad use.
set -uo pipefail

status=0

step() {
  local label=$1
  local began=$SECONDS
  shift
  echo "== $label"
  if "$@"; then
    echo "-- $label: ok ($((SECONDS - began))s)"
  else
    echo "-- $label: FAILED ($((SECONDS - began))s)"
    status=1
  fi
}

backend() {
  step "pnpm install" nice pnpm install --frozen-lockfile
  step "turbo lint typecheck test" nice pnpm turbo run lint typecheck test
  step "format:check" pnpm format:check
}

swift_format() { # package
  local package=$1
  local paths=(Package.swift Sources)
  if [[ -d packages/ios/$package/Tests ]]; then
    paths+=(Tests)
  fi
  (cd "packages/ios/$package" &&
    swift format lint --strict --recursive --configuration ../../../.swift-format "${paths[@]}")
}

# Passing tests print one line each; only failures, warnings and the summary are kept, cut to 300
# characters.
QUIET_TEST_LINES='!/^(✔|◇|↳|\[|Test Suite|\t Executed|Build )/ {print substr($0, 1, 300)}'

swift_test() { # package
  local package=$1
  (cd "packages/ios/$package" &&
    node ../scripts/check-imports.mjs &&
    nice swift test --explicit-target-dependency-import-check error -Xswiftc -warnings-as-errors \
      2>&1 | awk "$QUIET_TEST_LINES")
}

swift_suite() {
  step "design rules" node packages/ios/scripts/check-design.mjs
  step "design rule fixtures" node --test packages/ios/scripts/design-rules.test.mjs
  for package in contracts core design features payments pet; do
    step "swift-format $package" swift_format "$package"
  done
  # design imports SwiftUI throughout, so it has no Linux tests.
  for package in contracts core pet payments features; do
    step "swift test $package" swift_test "$package"
  done
}

case ${1:-} in
backend) backend ;;
swift) swift_suite ;;
*)
  echo "usage: scripts/checks.sh backend|swift" >&2
  exit 2
  ;;
esac
exit $status
