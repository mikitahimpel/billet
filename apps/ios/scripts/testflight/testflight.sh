#!/bin/bash
# Archives the app, checks the archive and uploads it to TestFlight; the same steps on a Mac and in
# .github/workflows/testflight.yml. Run through the flake, from a checkout (docs/testflight-ci.md):
#
#   nix run .#testflight -- [--server dev|prod] [--payments none|storekit] [--labs]
#                           [--build N] [--commit SHA] [--no-upload]
#
#   --server     the API the build talks to; prod only for the App Store candidate (default dev)
#   --payments   the store for coin packs (docs/payments.md); never the mock (default none)
#   --labs       compiles Settings > Labs in; never submit such a build for review
#   --build      the build number; it must be above every build App Store Connect has
#   --commit     a commit on main to build instead of main's newest
#   --no-upload  archives and checks the archive only: no dSYMs, no upload, no TestFlight note
#
# The source is the commit's, copied out of git into the work dir, so the checkout stays as it is.
# The steps (this script, check-archive.sh, asc.ts) are the checkout's: an older commit's own may
# expect other variables. The secrets come from the environment (.env.pass.testflight); on a Mac
# without them the script runs itself again under `pp run`.
#
# On a Mac the build signs with the development identity already in the login keychain and leaves
# the keychains alone. On GitHub Actions it makes a keychain for the run, where Xcode creates a new
# development certificate, and revokes that certificate at exit. Distribution signing happens in
# the cloud at export; no private key leaves Apple.
set -euo pipefail

WORK_ROOT=$HOME/Library/Caches/billet-testflight
# Each run keeps its archive and logs in runs/<time>; older ones are removed past this count.
RUNS_KEPT=3
# One above every build App Store Connect has, and never below 16: the first local archives went
# up to 15.
BUILD_FLOOR=16
# A bare host: the app ignores a scheme or a path and would ship without a server.
DEV_HOST=ourio-api-dev.gimpelllll.workers.dev
PROD_HOST=ourio-api.gimpelllll.workers.dev
PROCESSING_WAIT_SECONDS=900
POLL_SECONDS=30
QUIET_SECONDS=120
LABS_NOTE="Labs build: do not submit for review"
ENV_FILE=.env.pass.testflight

REPO=$(git rev-parse --show-toplevel)
SCRIPTS=$REPO/apps/ios/scripts/testflight

server=dev
payments=none
labs=NO
build=""
commit=""
upload=true

run_dir=""
key_dir=""
keychain=""
lock_held=false

# --- output ---------------------------------------------------------------------------------------

in_actions() { [[ ${GITHUB_ACTIONS:-} == true ]]; }

fail() {
  if in_actions; then
    echo "::error::$1" >&2
  else
    echo "testflight: $1" >&2
  fi
  exit 1
}

# A line for the run's summary: the job summary on GitHub, the end of the output on a Mac.
summary_lines=()
summary() {
  summary_lines+=("$1")
  if in_actions; then
    echo "$1" >>"$GITHUB_STEP_SUMMARY"
  fi
}

step() { echo "== $1"; }

usage() {
  sed -n '5,13p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

# --- arguments and secrets ------------------------------------------------------------------------

parse_args() {
  while (($# > 0)); do
    case $1 in
    --server)
      server=${2:-}
      shift
      ;;
    --payments)
      payments=${2:-}
      shift
      ;;
    --labs) labs=YES ;;
    --build)
      build=${2:-}
      shift
      ;;
    --commit)
      commit=${2:-}
      shift
      ;;
    --no-upload) upload=false ;;
    -h | --help) usage ;;
    *)
      echo "testflight: unknown argument '$1'" >&2
      usage
      ;;
    esac
    shift
  done
  case $server in
  dev | prod) ;;
  *) fail "--server is '$server', not dev or prod" ;;
  esac
  case $payments in
  none | storekit) ;;
  *) fail "--payments is '$payments', not none or storekit" ;;
  esac
  if [[ -n $build ]] && ! [[ $build =~ ^[1-9][0-9]{0,5}$ ]]; then
    fail "--build must be a whole number, not '$build'"
  fi
  if [[ -n $commit ]] && ! [[ $commit =~ ^[0-9a-f]{7,40}$ ]]; then
    fail "--commit must be a commit hash, not '$commit'"
  fi
}

missing_secrets() {
  local missing=""
  local name
  for name in ASC_KEY_ID ASC_ISSUER_ID ASC_P8; do
    if [[ -z ${!name:-} ]]; then
      missing="$missing $name"
    fi
  done
  echo "$missing"
}

# On a Mac, runs this script again under `pp run` once; on GitHub the Secrets step set them.
ensure_secrets() {
  local missing
  missing=$(missing_secrets)
  if [[ -z $missing ]]; then
    return
  fi
  if ! in_actions && [[ -z ${BILLET_TESTFLIGHT_UNDER_PP:-} ]]; then
    echo "Reading the secrets in $ENV_FILE from Proton Pass"
    export BILLET_TESTFLIGHT_UNDER_PP=1
    export PROTON_PASS_AGENT_REASON=${PROTON_PASS_AGENT_REASON:-"billet: TestFlight build"}
    exec pp run --env-file "$REPO/$ENV_FILE" -- "$REPO/apps/ios/scripts/testflight/testflight.sh" \
      "$@"
  fi
  fail "Missing in Proton Pass ($ENV_FILE):$missing. See docs/testflight-ci.md."
}

api_host() {
  case $server in
  dev) echo "$DEV_HOST" ;;
  prod) echo "$PROD_HOST" ;;
  esac
}

# --- the Mac --------------------------------------------------------------------------------------

# GitHub's runners carry several Xcodes and select-xcode.sh switches with sudo. A Mac keeps its own
# selection; another installed Xcode is picked for this run only, through DEVELOPER_DIR.
select_xcode() {
  if in_actions; then
    "$REPO/.github/scripts/select-xcode.sh" "$REPO/.xcode-version"
    return
  fi
  local wanted
  wanted=$(tr -d '[:space:]' <"$REPO/.xcode-version")
  if xcode_is "$wanted"; then
    xcodebuild -version | head -n 1
    return
  fi
  local app=/Applications/Xcode_${wanted}.app
  if [[ ! -d $app ]]; then
    fail "the selected Xcode is not $wanted (.xcode-version), and $app is not installed"
  fi
  export DEVELOPER_DIR=$app/Contents/Developer
  xcode_is "$wanted" || fail "$app is not Xcode $wanted"
  echo "Xcode $wanted from $app"
}

xcode_is() { # version
  local first
  # Captured, not piped: `head` closing the pipe early makes xcodebuild abort on the broken pipe.
  first=$(xcodebuild -version)
  first=${first%%$'\n'*}
  # An app named Xcode_26.6.0 reports itself as "Xcode 26.6".
  [[ $first == "Xcode $1" || $first == "Xcode ${1%.0}" ]]
}

# One TestFlight run at a time on a machine: the source and DerivedData folders are shared.
take_lock() {
  local lock=$WORK_ROOT/testflight.lock
  until shlock -f "$lock" -p $$; do
    echo "waiting: another TestFlight run holds $lock (pid $(cat "$lock" 2>/dev/null))"
    sleep "$POLL_SECONDS"
  done
  lock_held=true
}

# Another session's archive or export on this Mac (a release by hand) shares the signing identity
# and the CPUs: wait until none has run for QUIET_SECONDS, since an export starts a few seconds
# after its archive ends. A GitHub runner runs nothing else.
wait_for_other_archives() {
  if in_actions; then
    return
  fi
  local quiet=0
  while ((quiet < QUIET_SECONDS)); do
    if pgrep -f 'xcodebuild.*( archive|-exportArchive)' >/dev/null; then
      echo "waiting: another xcodebuild archive or export is running"
      quiet=0
    else
      quiet=$((quiet + POLL_SECONDS))
    fi
    sleep "$POLL_SECONDS"
  done
}

prepare_work_dir() {
  mkdir -p "$WORK_ROOT/runs"
  local old
  # Newest first; everything past RUNS_KEPT - 1 goes, leaving room for this run. Run folders are
  # named by time, so they sort by name.
  while read -r old; do
    rm -rf "${WORK_ROOT:?}/runs/$old"
  done < <(find "$WORK_ROOT/runs" -mindepth 1 -maxdepth 1 -exec basename {} \; | sort -r |
    tail -n +"$RUNS_KEPT")
  run_dir=$WORK_ROOT/runs/$(date +%Y%m%d-%H%M%S)
  mkdir -p "$run_dir"
  echo "Work dir: $run_dir"
}

# --- source ---------------------------------------------------------------------------------------

# A build comes from main: its newest commit, or an earlier one on it for a hotfix.
resolve_commit() {
  if ! in_actions; then
    git -C "$REPO" fetch --quiet origin main
  fi
  local target=${commit:-origin/main}
  local sha
  sha=$(git -C "$REPO" rev-parse --verify --quiet "$target^{commit}") ||
    fail "$target is not a commit here"
  git -C "$REPO" merge-base --is-ancestor "$sha" origin/main || fail "$target is not on main"
  echo "$sha"
}

# git archive gives the commit's files and nothing else: no local changes, no build output.
export_source() { # sha
  local source=$WORK_ROOT/src
  rm -rf "$source"
  mkdir -p "$source"
  git -C "$REPO" archive "$1" | tar -x -C "$source"
  git -C "$REPO" log --oneline -1 "$1"
}

# --- App Store Connect key and signing ------------------------------------------------------------

# The secret may hold the .p8 as it is or base64-encoded. The file is removed at exit.
write_key() {
  key_dir=$run_dir/asc
  local key=$key_dir/AuthKey_${ASC_KEY_ID}.p8
  local previous_umask
  previous_umask=$(umask)
  umask 077
  mkdir -p "$key_dir"
  if printf '%s' "$ASC_P8" | grep -q -- '-----BEGIN PRIVATE KEY-----'; then
    printf '%s\n' "$ASC_P8" >"$key"
  else
    printf '%s' "$ASC_P8" | base64 -D >"$key"
  fi
  umask "$previous_umask"
  openssl pkey -in "$key" -noout || fail "ASC_P8 is not a readable private key"
  export ASC_KEY_PATH=$key
}

# GitHub only: a keychain for this run, for the development certificate Xcode makes there.
make_run_keychain() {
  keychain=$RUNNER_TEMP/signing.keychain-db
  local password
  password=$(uuidgen)
  echo "::add-mask::$password"
  security create-keychain -p "$password" "$keychain"
  security set-keychain-settings -lut 3600 "$keychain"
  security unlock-keychain -p "$password" "$keychain"
  local others
  others=$(security list-keychains -d user | tr -d '"')
  # shellcheck disable=SC2086 # one keychain path per word, as security prints them
  security list-keychains -d user -s "$keychain" $others
  security default-keychain -d user -s "$keychain"
}

# A Mac signs with the development identity it already has; Xcode would otherwise make a new
# certificate in the login keychain, and nothing here revokes one there.
check_local_identity() {
  if security find-identity -v -p codesigning | grep -q 'Apple Development'; then
    return
  fi
  fail "no Apple Development identity in this Mac's keychain; archive once in Xcode to make one"
}

pick_build_number() {
  local floor=${build:-$BUILD_FLOOR}
  local number
  number=$(node "$SCRIPTS/asc.ts" next-build --floor "$floor")
  if [[ -n $build && $number != "$build" ]]; then
    fail "Build $build is not above every build App Store Connect has; the next free one is $number"
  fi
  build=$number
  echo "Build number: $build"
}

# --- archive and check ----------------------------------------------------------------------------

# BILLET_API_HOST is read by the build into Info.plist's BilletAPIHost (Nooki/Server/Backend.swift).
# BILLET_PAYMENTS picks the store for coin packs (docs/payments.md), never the mock: this binary is
# the one App Review and the App Store get. BILLET_LABS stays empty unless asked, so Labs is
# compiled out. BILLET_SENTRY_DSN goes into Info.plist's SentryDSN (Nooki/Crashes/CrashReports.swift);
# empty, the build reports no crashes.
archive() {
  local source=$WORK_ROOT/src
  local log=$run_dir/archive.log
  local labs_setting=""
  if [[ $labs == YES ]]; then
    labs_setting=YES
  fi
  (cd "$source/apps/ios" && xcodegen generate --quiet)
  wait_for_other_archives
  local status=0
  BILLET_API_HOST=$(api_host) \
    BILLET_SENTRY_DSN=${SENTRY_IOS_DSN:-} \
    BILLET_PAYMENTS=$payments \
    BILLET_LABS=$labs_setting \
    xcodebuild archive \
    -project "$source/apps/ios/Billet.xcodeproj" -scheme Billet -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$run_dir/Billet.xcarchive" \
    -derivedDataPath "$WORK_ROOT/derived" \
    -allowProvisioningUpdates \
    -authenticationKeyPath "$ASC_KEY_PATH" \
    -authenticationKeyID "$ASC_KEY_ID" \
    -authenticationKeyIssuerID "$ASC_ISSUER_ID" \
    CURRENT_PROJECT_VERSION="$build" >"$log" 2>&1 || status=$?
  grep -E 'error:|\*\* ARCHIVE (SUCCEEDED|FAILED)|No signing certificate|requires a provisioning profile' \
    "$log" | sort -u | cut -c1-300 | head -40 || true
  echo "log: $log"
  return $status
}

# The summary names the host once the check has confirmed it is the one in the app.
check_archive() {
  API_HOST=$(api_host) EXPECT_LABS=$labs EXPECT_PAYMENTS=$payments \
    "$SCRIPTS/check-archive.sh" "$run_dir/Billet.xcarchive" "$build" |
    tee "$run_dir/check-archive.log"
  summary "API host: \`$(api_host)\`"
}

# --- upload ---------------------------------------------------------------------------------------

# The archive's dSYMs, so Sentry can symbolicate this build's crashes. The organization token names
# the org; the project is `ios`.
upload_dsyms() {
  if [[ -z ${SENTRY_AUTH_TOKEN:-} ]]; then
    echo "SENTRY_AUTH_TOKEN is not set; no dSYMs uploaded."
    return
  fi
  sentry-cli debug-files upload --project ios --include-sources "$run_dir/Billet.xcarchive/dSYMs"
  summary "dSYMs: uploaded to Sentry"
}

upload_to_testflight() {
  local log=$run_dir/export.log
  local status=0
  wait_for_other_archives
  xcodebuild -exportArchive \
    -archivePath "$run_dir/Billet.xcarchive" -exportPath "$run_dir/export" \
    -exportOptionsPlist "$WORK_ROOT/src/apps/ios/ExportOptions-external.plist" \
    -allowProvisioningUpdates \
    -authenticationKeyPath "$ASC_KEY_PATH" \
    -authenticationKeyID "$ASC_KEY_ID" \
    -authenticationKeyIssuerID "$ASC_ISSUER_ID" >"$log" 2>&1 || status=$?
  grep -E 'error:|\*\* EXPORT (SUCCEEDED|FAILED)|Upload succeeded|Uploaded' \
    "$log" | sort -u | cut -c1-300 | head -40 || true
  echo "log: $log"
  return $status
}

processing_state() {
  local line
  line=$(node "$SCRIPTS/asc.ts" state --build "$build" --wait "$PROCESSING_WAIT_SECONDS")
  summary "$line"
}

mark_labs_build() {
  node "$SCRIPTS/asc.ts" what-to-test --build "$build" --text "$LABS_NOTE"
}

# --- exit -----------------------------------------------------------------------------------------

# Xcode makes a new Apple Development certificate through the key on every GitHub run, in the
# run's keychain, and the team may hold only a few: revoke the ones there, whatever failed before.
# Distribution certificates are never touched.
clean_up() {
  local status=$?
  if [[ -n $keychain && -n ${ASC_KEY_PATH:-} ]]; then
    node "$SCRIPTS/asc.ts" revoke-run-certificates --keychain "$keychain" || status=1
  fi
  if [[ -n $keychain ]]; then
    security delete-keychain "$keychain" || true
    security default-keychain -d user -s login.keychain-db || true
  fi
  if [[ -n $key_dir ]]; then
    rm -rf "$key_dir"
  fi
  if [[ $lock_held == true ]]; then
    rm -f "$WORK_ROOT/testflight.lock"
  fi
  if ((${#summary_lines[@]} > 0)); then
    echo
    printf '%s\n' "${summary_lines[@]}"
  fi
  if [[ -n $run_dir ]]; then
    echo "archive and logs: $run_dir"
  fi
  exit $status
}

main() {
  parse_args "$@"
  ensure_secrets "$@"
  mkdir -p "$WORK_ROOT"
  trap clean_up EXIT

  if [[ $labs == YES ]]; then
    summary "**$LABS_NOTE**"
  fi
  summary "Coin packs store: \`$payments\`"

  step "Xcode"
  select_xcode
  "$REPO/.github/scripts/metal-toolchain.sh"

  step "Source"
  take_lock
  prepare_work_dir
  local sha
  sha=$(resolve_commit)
  export_source "$sha"

  step "Signing"
  write_key
  if in_actions; then
    make_run_keychain
  else
    check_local_identity
  fi
  pick_build_number

  step "Archive"
  archive
  step "Check the archive"
  check_archive

  local reports=off
  if [[ -n ${SENTRY_IOS_DSN:-} ]]; then
    reports=on
  fi
  summary "Crash reports: $reports"
  if [[ $upload == false ]]; then
    echo "--no-upload: nothing uploaded"
    return
  fi

  step "dSYMs"
  upload_dsyms
  step "Upload to TestFlight"
  upload_to_testflight
  step "Processing state"
  processing_state
  if [[ $labs == YES ]]; then
    mark_labs_build
  fi
}

main "$@"
