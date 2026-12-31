#!/bin/bash
# Archives the app, checks it and uploads it to TestFlight, on a Mac and in testflight.yml alike
# (docs/testflight-ci.md):
#
#   nix run .#testflight -- [--server dev|prod] [--payments none|storekit] [--labs]
#                           [--build N] [--commit SHA] [--no-upload]
#
# The source is origin/main (or --commit, which must be on it), copied out of git. On a Mac the
# secrets come through `pp run` and the build signs with the login keychain's development identity;
# on GitHub the build signs in a keychain made for the run, whose certificate is revoked at exit.
set -euo pipefail

WORK=$HOME/Library/Caches/billet-testflight
# The first local archives went up to 15.
BUILD_FLOOR=16
# An export starts a few seconds after its archive ends.
QUIET_SECONDS=120
ENV_FILE=.env.pass.testflight
LABS_NOTE="Labs build: do not submit for review"

REPO=$(git rev-parse --show-toplevel)
SCRIPTS=$REPO/apps/ios/scripts/testflight
ARCHIVE=$WORK/Billet.xcarchive

server=dev
payments=storekit
labs=NO
build=""
commit=""
upload=true
keychain=""
host=""

in_actions() { [[ ${GITHUB_ACTIONS:-} == true ]]; }

fail() {
  if in_actions; then echo "::error::$1" >&2; else echo "testflight: $1" >&2; fi
  exit 1
}

# Printed, and on GitHub also written to the job summary.
summary() {
  echo "$1"
  if in_actions; then echo "$1" >>"$GITHUB_STEP_SUMMARY"; fi
}

parse_args() {
  while (($# > 0)); do
    case $1 in
    --server) server=${2:-} && shift ;;
    --payments) payments=${2:-} && shift ;;
    --labs) labs=YES ;;
    --build) build=${2:-} && shift ;;
    --commit) commit=${2:-} && shift ;;
    --no-upload) upload=false ;;
    *) sed -n '5,6p' "$0" >&2 && exit 2 ;;
    esac
    shift
  done
  # A bare host: the app ignores a scheme or a path and would ship without a server.
  case $server in
  dev) host=ourio-api-dev.gimpelllll.workers.dev ;;
  prod) host=ourio-api.gimpelllll.workers.dev ;;
  *) fail "--server is '$server', not dev or prod" ;;
  esac
  [[ $payments == none || $payments == storekit ]] || fail "--payments is '$payments'"
  [[ -z $build || $build =~ ^[1-9][0-9]{0,5}$ ]] || fail "--build is '$build'"
  [[ -z $commit || $commit =~ ^[0-9a-f]{7,40}$ ]] || fail "--commit is '$commit'"
}

# On a Mac without the secrets, runs itself again under `pp run`, once.
ensure_secrets() {
  [[ -n ${ASC_KEY_ID:-} && -n ${ASC_ISSUER_ID:-} && -n ${ASC_P8:-} ]] && return
  if ! in_actions && [[ -z ${BILLET_TESTFLIGHT_UNDER_PP:-} ]]; then
    export BILLET_TESTFLIGHT_UNDER_PP=1
    export PROTON_PASS_AGENT_REASON=${PROTON_PASS_AGENT_REASON:-"billet: TestFlight build"}
    exec pp run --env-file "$REPO/$ENV_FILE" -- "$SCRIPTS/testflight.sh" "$@"
  fi
  fail "ASC_KEY_ID, ASC_ISSUER_ID or ASC_P8 missing in Proton Pass ($ENV_FILE)"
}

# GitHub switches Xcode with sudo; a Mac must already have the one in .xcode-version selected.
select_xcode() {
  if in_actions; then
    "$REPO/.github/scripts/select-xcode.sh" "$REPO/.xcode-version"
    return
  fi
  local wanted selected
  wanted=$(tr -d '[:space:]' <"$REPO/.xcode-version")
  selected=$(xcodebuild -version)
  [[ ${selected%%$'\n'*} == "Xcode $wanted" ]] || fail "select Xcode $wanted (.xcode-version)"
}

# Another session's archive or upload on this Mac (a release by hand) goes first.
wait_for_other_archives() {
  local quiet=0
  while ((quiet < QUIET_SECONDS)); do
    if pgrep -f 'xcodebuild.*( archive|-exportArchive)' >/dev/null; then
      echo "waiting: another xcodebuild archive or export is running"
      quiet=0
    fi
    sleep 30
    quiet=$((quiet + 30))
  done
}

# The commit's files only: no local changes, no build output.
export_source() {
  in_actions || git -C "$REPO" fetch --quiet origin main
  local sha
  sha=$(git -C "$REPO" rev-parse --verify --quiet "${commit:-origin/main}^{commit}") ||
    fail "${commit:-origin/main} is not a commit here"
  git -C "$REPO" merge-base --is-ancestor "$sha" origin/main || fail "$sha is not on main"
  rm -rf "$WORK/src" "$ARCHIVE" "$WORK/export"
  mkdir -p "$WORK/src"
  git -C "$REPO" archive "$sha" | tar -x -C "$WORK/src"
  git -C "$REPO" log --oneline -1 "$sha"
}

# The secret holds the .p8 as it is or base64-encoded.
write_key() {
  export ASC_KEY_PATH=$WORK/asc/AuthKey_${ASC_KEY_ID}.p8
  (
    umask 077
    mkdir -p "$WORK/asc"
    if [[ $ASC_P8 == *"-----BEGIN PRIVATE KEY-----"* ]]; then
      printf '%s\n' "$ASC_P8" >"$ASC_KEY_PATH"
    else
      printf '%s' "$ASC_P8" | base64 -D >"$ASC_KEY_PATH"
    fi
  )
  openssl pkey -in "$ASC_KEY_PATH" -noout || fail "ASC_P8 is not a readable private key"
}

# GitHub: Xcode makes a new development certificate on each run, in this keychain.
make_run_keychain() {
  keychain=$RUNNER_TEMP/signing.keychain-db
  local password
  password=$(uuidgen)
  echo "::add-mask::$password"
  security create-keychain -p "$password" "$keychain"
  security set-keychain-settings -lut 3600 "$keychain"
  security unlock-keychain -p "$password" "$keychain"
  # shellcheck disable=SC2046 # one keychain path per word
  security list-keychains -d user -s "$keychain" $(security list-keychains -d user | tr -d '"')
  security default-keychain -d user -s "$keychain"
}

# A Mac: without an identity Xcode would make a certificate in the login keychain, never revoked.
check_local_identity() {
  security find-identity -v -p codesigning | grep -q 'Apple Development' ||
    fail "no Apple Development identity in the keychain; archive once in Xcode"
}

pick_build_number() {
  local number
  number=$(node "$SCRIPTS/asc.ts" next-build --floor "${build:-$BUILD_FLOOR}")
  [[ -z $build || $number == "$build" ]] ||
    fail "build $build is not above every build App Store Connect has; the next free one is $number"
  build=$number
  echo "Build number: $build"
}

# Prints the log's errors and outcome lines; the whole log stays next to the archive.
xcodebuild_logged() { # log pattern xcodebuild-args...
  local log=$1 pattern=$2 status=0
  shift 2
  xcodebuild "$@" -allowProvisioningUpdates -authenticationKeyPath "$ASC_KEY_PATH" \
    -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID" \
    >"$log" 2>&1 || status=$?
  grep -E "error:|$pattern" "$log" | sort -u | cut -c1-300 | head -40 || true
  echo "log: $log"
  return $status
}

# The BILLET_ variables become Info.plist keys (docs/payments.md, docs/analytics.md#crashes).
# Never the mock store: this binary is the one App Review gets. Labs stays out unless asked.
archive() {
  (cd "$WORK/src/apps/ios" && xcodegen generate --quiet)
  in_actions || wait_for_other_archives
  local labs_setting=""
  [[ $labs == NO ]] || labs_setting=YES
  BILLET_API_HOST=$host BILLET_SENTRY_DSN=${SENTRY_IOS_DSN:-} BILLET_PAYMENTS=$payments \
    BILLET_LABS=$labs_setting xcodebuild_logged "$WORK/archive.log" \
    '\*\* ARCHIVE (SUCCEEDED|FAILED)|No signing certificate|requires a provisioning profile' \
    archive -project "$WORK/src/apps/ios/Billet.xcodeproj" -scheme Billet -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" -derivedDataPath "$WORK/derived" \
    CURRENT_PROJECT_VERSION="$build"
}

upload_build() {
  if [[ -n ${SENTRY_AUTH_TOKEN:-} ]]; then
    sentry-cli debug-files upload --project ios --include-sources "$ARCHIVE/dSYMs"
    summary "dSYMs: uploaded to Sentry"
  fi
  in_actions || wait_for_other_archives
  xcodebuild_logged "$WORK/export.log" '\*\* EXPORT (SUCCEEDED|FAILED)|Upload succeeded|Uploaded' \
    -exportArchive -archivePath "$ARCHIVE" -exportPath "$WORK/export" \
    -exportOptionsPlist "$WORK/src/apps/ios/ExportOptions-external.plist"
  summary "$(node "$SCRIPTS/asc.ts" state --build "$build" --wait 2700)"
  if [[ $labs == YES ]]; then
    node "$SCRIPTS/asc.ts" what-to-test --build "$build" --text "$LABS_NOTE"
  fi
}

# Revokes only the development certificates in the run's keychain, also after a failure.
clean_up() {
  local status=$?
  if [[ -n $keychain ]]; then
    node "$SCRIPTS/asc.ts" revoke-run-certificates --keychain "$keychain" || status=1
    security delete-keychain "$keychain" || true
    security default-keychain -d user -s login.keychain-db || true
  fi
  rm -rf "$WORK/asc"
  exit $status
}

main() {
  parse_args "$@"
  ensure_secrets "$@"
  mkdir -p "$WORK"
  trap clean_up EXIT
  [[ $labs == NO ]] || summary "**$LABS_NOTE**"
  summary "Coin packs store: \`$payments\`"

  select_xcode
  "$REPO/.github/scripts/metal-toolchain.sh"
  export_source
  write_key
  if in_actions; then make_run_keychain; else check_local_identity; fi
  pick_build_number
  archive
  API_HOST=$host EXPECT_LABS=$labs EXPECT_PAYMENTS=$payments \
    "$SCRIPTS/check-archive.sh" "$ARCHIVE" "$build"
  summary "API host: \`$host\`"
  summary "Crash reports: $([[ -n ${SENTRY_IOS_DSN:-} ]] && echo on || echo off)"
  if [[ $upload == true ]]; then upload_build; fi
  echo "archive and logs: $WORK"
}

main "$@"
