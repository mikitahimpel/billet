#!/bin/bash
# CI's checks, one definition for CI and for a machine. Run through the flake:
#   nix run .#test-backend           TypeScript (Mac and Linux)
#   nix run .#test-swift             the Swift packages that build on Linux
#   nix run .#test-ios [--packages | --app] [--all] [xcodebuild arguments]   on a Mac: what a pull
#                                    request's iOS run checks; the app's tests a change can reach,
#                                    every one with --all. UI tests only when named (-only-testing).
# The iOS workflow calls the same steps: ios-packages, ios-build, ios-test.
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

# --- iOS, on a Mac -------------------------------------------------------------------------------
#
# IOS_OUT holds the app's DerivedData (app-tests), its logs and result bundles; CI points it at
# RUNNER_TEMP, where the workflow's other steps read them. IOS_SIMULATOR is the test Simulator's
# UDID.

ios_packages() {
  step "swift-format" pnpm turbo run ios:format:check
  # Nobody reads an index here; building it costs compile time.
  step "swift test" pnpm turbo run ios:test -- --disable-index-store
  step "swift build" pnpm turbo run ios:build -- --disable-index-store
}

in_actions() { [[ ${GITHUB_ACTIONS:-} == true ]]; }
group() { if in_actions; then echo "::group::$1"; else echo "== $1"; fi; }
end_group() { if in_actions; then echo "::endgroup::"; fi; }
summary() { echo "$1" >>"${GITHUB_STEP_SUMMARY:-/dev/null}"; }

# Seconds since the build started on every line, to see what the build and the tests wait for.
# xcodebuild must run with NSUnbufferedIO=YES, or it hands its output over minutes late.
stamp() {
  perl -MTime::HiRes=time -ne 'BEGIN { $| = 1 } printf "%7.1f %s", time - $ENV{STEP_START}, $_'
}

# Sets BUILD_SETTINGS. Without Warmbuild's xcconfig, maps this checkout and its DerivedData to
# fixed names, so the compilation cache every worktree shares (project.yml) hits for another
# worktree's build of the same source. Only command-line settings reach the Swift packages'
# targets. Warmbuild maps paths the way CI does, and command-line mappings would override it.
ios_build_settings() {
  BUILD_SETTINGS=(CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO)
  if [[ -n ${XCODE_XCCONFIG_FILE:-} ]]; then
    return
  fi
  local root=$PWD
  local map="\$(PROJECT_TEMP_DIR)=/^derived \$(BUILT_PRODUCTS_DIR)=/^built"
  map+=" \$(OBJROOT)/../..=/^dd $root=/^workspace"
  BUILD_SETTINGS+=(
    SWIFT_ENABLE_PREFIX_MAPPING=YES CLANG_ENABLE_PREFIX_MAPPING=YES
    SWIFT_ENABLE_PROJECT_PREFIX_MAPPING=YES CLANG_ENABLE_PROJECT_PREFIX_MAPPING=YES
    SWIFT_OTHER_PREFIX_MAPPINGS="$map" CLANG_OTHER_PREFIX_MAPPINGS="$map"
    # A session file's path and time are part of every Clang module's key.
    CLANG_MODULES_BUILD_SESSION_FILE=
  )
}

ios_build() {
  local log=$IOS_OUT/app-tests.log
  local started
  started=$(date +%s)
  echo "$started" >"$IOS_OUT/timeline-start"
  export STEP_START=$started
  ios_build_settings
  (cd apps/ios && xcodegen generate --quiet) || return 1
  local result=0
  NSUnbufferedIO=YES xcodebuild build-for-testing \
    -project apps/ios/Billet.xcodeproj -scheme Billet \
    -destination "id=$IOS_SIMULATOR" -derivedDataPath "$IOS_OUT/app-tests" \
    -resultBundlePath "$IOS_OUT/app-build.xcresult" -showBuildTimingSummary \
    "${BUILD_SETTINGS[@]}" 2>&1 |
    tee "$log" >(stamp >>"$IOS_OUT/app-timeline.log") |
    { grep --line-buffered -E 'error:' || true; } || result=1
  local took=$(($(date +%s) - started))
  echo "Build: $took s"
  # Where the build's minutes go: compiling, linking, asset catalogs, the Metal shader.
  local timing
  timing=$(sed -n '/Build Timing Summary/,/^\*\*/p' "$log" | head -n 60)
  group "Build timing summary"
  echo "$timing"
  end_group
  summary "$(printf '### Build timing\nbuild %s s\n```\n%s\n```' "$took" "$timing")"
  if ((result != 0)); then
    group "Last 120 lines of the build log"
    tail -n 120 "$log"
    end_group
  fi
  return $result
}

# The tests to run come as arguments: -only-testing and -skip-testing, and any other xcodebuild
# argument.
ios_test() {
  local log=$IOS_OUT/app-tests.log
  export STEP_START
  STEP_START=$(cat "$IOS_OUT/timeline-start" 2>/dev/null || date +%s)
  local started
  started=$(date +%s)
  echo "Testing on $IOS_SIMULATOR"
  # Booted only after the build: a fresh Simulator's first boot keeps the CPUs busy for minutes,
  # and beside a build it held xcodebuild's first project load for up to 6 minutes on a runner.
  xcrun simctl bootstatus "$IOS_SIMULATOR" -b >"$IOS_OUT/simulator-boot.log" 2>&1 || true
  local booted
  booted=$(date +%s)
  ios_build_settings
  local result=0
  # Each test may run 3 min (5 at most). Diagnostics after the tests (logs, spindumps) took minutes
  # on a runner and nobody reads them on a green run.
  NSUnbufferedIO=YES xcodebuild test-without-building \
    -project apps/ios/Billet.xcodeproj -scheme Billet -destination "id=$IOS_SIMULATOR" \
    -derivedDataPath "$IOS_OUT/app-tests" -resultBundlePath "$IOS_OUT/app-tests.xcresult" \
    -collect-test-diagnostics never -test-timeouts-enabled YES \
    -default-test-execution-time-allowance 180 -maximum-test-execution-time-allowance 300 \
    "${BUILD_SETTINGS[@]}" "$@" 2>&1 |
    tee -a "$log" >(stamp >>"$IOS_OUT/app-timeline.log") |
    { grep --line-buffered -E "Test Case '.*' (started|passed|failed)|exceeded execution time" ||
      true; } || result=1
  local tested
  tested=$(date +%s)
  # A running Simulator keeps the CPUs busy, and Warmbuild's post step on CI starts Xcode tools to
  # read the result bundle.
  xcrun simctl shutdown "$IOS_SIMULATOR" 2>/dev/null || true
  local timing="Simulator boot $((booted - started)) s, tests $((tested - booted)) s"
  echo "App tests: $timing"
  summary "$timing"
  # The failures and each run's total; every passing test would bury them.
  grep -E "error:|✘|✔ Test run|Test Case '.*' failed|\*\* TEST (SUCCEEDED|FAILED)" "$log" || true
  if ((result != 0)); then
    group "Last 120 lines of the test log"
    tail -n 120 "$log"
    end_group
  fi
  return $result
}

# --- nix run .#test-ios: the same steps on this Mac, among other worktrees' builds ----------------

# Builds wait for a quiet Mac (1-minute load under BILLET_MAX_LOAD) and take the build lock that
# every worktree shares, one build at a time.
DEFAULT_MAX_LOAD=40
BUILD_LOCK=$HOME/.billet-manager/build.lock

wait_for_a_quiet_mac() {
  local max_load=${BILLET_MAX_LOAD:-$DEFAULT_MAX_LOAD}
  # sysctl prints "{ 1-minute 5-minute 15-minute }".
  until (($(sysctl -n vm.loadavg | awk '{ print int($2) }') < max_load)); do
    echo "waiting: load $(sysctl -n vm.loadavg)"
    sleep 30
  done
}

locked() {
  mkdir -p "$(dirname "$BUILD_LOCK")"
  wait_for_a_quiet_mac
  until shlock -f "$BUILD_LOCK" -p $$; do sleep 15; done
  local result=0
  "$@" || result=$?
  if [[ $(cat "$BUILD_LOCK" 2>/dev/null) == "$$" ]]; then
    rm -f "$BUILD_LOCK"
  fi
  return $result
}

# The app's tests a change can reach, as xcodebuild arguments; nothing (every test) without
# Warmbuild. Paths that never reach a test are the ones ios.yml's test selection ignores.
reachable_tests() {
  if ! command -v warmbuild >/dev/null; then
    echo "Warmbuild missing: every test runs" >&2
    return
  fi
  local selection
  if ! selection=$(warmbuild tests --changed --scheme Billet --ignore '^(lint|scripts)/'); then
    echo "Warmbuild couldn't select tests: every test runs" >&2
    return
  fi
  echo "$selection"
}

skips_every_app_test() {
  local arguments=" $* "
  [[ $arguments == *" -skip-testing:OurioTests "* &&
    $arguments == *" -skip-testing:OurioWidgetsTests "* ]] && ! names_tests "$@"
}

names_tests() {
  local argument
  for argument in "$@"; do
    if [[ $argument == -only-testing* ]]; then
      return 0
    fi
  done
  return 1
}

# maitred's simulators are named `<prefix>-<slot>`, the prefix set in its config or maitred-sim.
maitred_sim_prefix() {
  local config=$HOME/.config/maitred/config.toml
  local prefix
  prefix=$(sed -n 's/^ *MAITRED_SIM_PREFIX *= *"\(.*\)"/\1/p' "$config" 2>/dev/null | head -n 1)
  echo "${prefix:-maitred-sim}"
}

# Whether every simulator in maitred's pool is the model pick-simulator.sh chose: the Gallery's
# references are drawn on that model, and another one moves every screen 16–30 pt.
maitred_pool_matches() {
  local model
  model=$(simulator_model "$IOS_SIMULATOR")
  local prefix
  prefix=$(maitred_sim_prefix)
  xcrun simctl list -j devices | jq -e --arg prefix "$prefix-" --arg model "$model" '
    [.devices[][] | select(.name | startswith($prefix))]
    | length > 0 and all(.deviceTypeIdentifier == $model)' >/dev/null
}

simulator_model() {
  xcrun simctl list -j devices |
    jq -r --arg udid "$1" '[.devices[][] | select(.udid == $udid)] | first | .deviceTypeIdentifier'
}

# Runs the command on a simulator held from maitred, this Mac's lock daemon, so the run counts
# against the Mac's simulator slots and the simulator goes back when the tests end. CI has no
# maitred; BILLET_TEST_SIMULATOR, or a pool of another model, keeps the simulator picked above.
on_maitred_simulator() {
  if [[ -n ${BILLET_TEST_SIMULATOR:-} ]] || ! command -v maitred >/dev/null; then
    "$@"
    return
  fi
  if ! maitred_pool_matches; then
    echo "maitred's simulators aren't the Gallery's model; testing on $IOS_SIMULATOR" >&2
    "$@"
    return
  fi
  local lease
  lease=$(maitred acquire ios-sim --task "test-ios-$(basename "$PWD")" --json) || return 1
  local picked=$IOS_SIMULATOR
  IOS_SIMULATOR=$(jq -r '.handle // empty' <<<"$lease")
  local result=0
  if [[ -n $IOS_SIMULATOR ]]; then
    "$@" || result=$?
  else
    echo "maitred handed out no simulator: $lease" >&2
    result=1
  fi
  maitred release ios-sim >/dev/null || true
  IOS_SIMULATOR=$picked
  return $result
}

ios_local() {
  local part=all
  local every_test=false
  while (($# > 0)); do
    case $1 in
    --packages) part=packages ;;
    --app) part=app ;;
    --all) every_test=true ;;
    *) break ;;
    esac
    shift
  done
  if [[ $part != app ]]; then
    locked ios_packages
  fi
  if [[ $part == packages ]]; then
    return
  fi
  local warmbuild_config=$HOME/.warmbuild/warmbuild.xcconfig
  if grep -q '^COMPILATION_CACHE_REMOTE_SERVICE_PATH' "$warmbuild_config" 2>/dev/null; then
    echo "Warmbuild: on"
    export XCODE_XCCONFIG_FILE=$warmbuild_config
  fi
  # TEST_RUNNER_ variables reach the tests without the prefix: BILLET_REPO is Repo.root, which a
  # #filePath mapped for the shared compilation cache can't give.
  export TEST_RUNNER_BILLET_REPO=$PWD
  IOS_SIMULATOR=${BILLET_TEST_SIMULATOR:-$(.github/scripts/pick-simulator.sh)}
  if [[ -z $IOS_SIMULATOR ]]; then
    echo "no iPhone Simulator available; set BILLET_TEST_SIMULATOR" >&2
    status=1
    return
  fi
  # Under ~/Library/Caches: Swift compile keys from a DerivedData under /tmp never match CI's.
  # One folder per worktree, emptied at the start: a run that was killed never reached the trap
  # below, and its DerivedData and result bundles would otherwise stay for good.
  IOS_OUT=$HOME/Library/Caches/billet-verify/$(basename "$PWD")
  rm -rf "$IOS_OUT"
  mkdir -p "$IOS_OUT"
  # The logs stay; the rest is hundreds of megabytes a run.
  trap 'rm -rf "$IOS_OUT/app-tests" "$IOS_OUT"/*.xcresult' EXIT
  local tests=()
  if ! names_tests "$@"; then
    if [[ $every_test == false ]]; then
      # One word per -only-testing/-skip-testing argument.
      read -r -a tests <<<"$(reachable_tests)"
    fi
    # As on a pull request.
    tests+=(-skip-testing:OurioUITests)
  fi
  if ! locked ios_build; then
    status=1
    return
  fi
  # Written so for macOS's bash 3.2, where "${tests[@]}" of an empty array fails under set -u.
  if skips_every_app_test ${tests[@]+"${tests[@]}"}; then
    echo "No app test reaches this change (--all runs them all)."
  else
    locked on_maitred_simulator ios_test ${tests[@]+"${tests[@]}"} "$@" || status=1
  fi
  echo "logs: $IOS_OUT"
}

case ${1:-} in
backend) backend ;;
swift) swift_suite ;;
ios-packages) ios_packages ;;
ios-build) ios_build || status=1 ;;
ios-test)
  shift
  ios_test "$@" || status=1
  ;;
ios)
  shift
  ios_local "$@"
  ;;
*)
  echo "usage: scripts/checks.sh backend|swift|ios [...]|ios-packages|ios-build|ios-test [...]" >&2
  exit 2
  ;;
esac
exit $status
