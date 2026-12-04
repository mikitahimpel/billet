#!/bin/bash
# CI's checks that need no Mac. Run through the flake: nix run .#test-backend, .#test-swift.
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

# Drops the line each passing test prints.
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
