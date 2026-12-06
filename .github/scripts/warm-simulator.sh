#!/bin/bash
# Launches the app once on a freshly booted Simulator and waits until its splash lifts, so the first UI test does
# not pay for the Simulator's first boot. For minutes after `bootstatus` returns, SpringBoard and the notification
# daemon wait on assetsd, searchd and biomed; the app's first launch then sat on its launch screen for one to two
# minutes, and the test that happened to run first went past its 3-minute allowance (DrawCloseTests, run
# 47574484276). On fresh Simulators on a Mac that test took 60 to 102 s cold and 30 s after this warm-up.
# The wait is bounded and never fails the job: the tests themselves still judge the app.
# Usage: warm-simulator.sh <udid> <path to the .app>
set -uo pipefail

udid=$1
app=$2
bundle=com.ourio.app
# First launches took 130 to 190 s on a fresh Simulator on a fast Mac; past this a launch is taken as stuck.
limit=300

started=$(date +%s)
if ! xcrun simctl install "$udid" "$app"; then
  echo "Warm-up skipped: the app did not install"
  exit 0
fi

lines=$(mktemp)
xcrun simctl spawn "$udid" log stream --level info \
  --predicate "subsystem == \"$bundle\" AND category == \"launch\"" > "$lines" 2>/dev/null &
stream=$!
# The same arguments as the UI tests' plain Home launch, so Home and not onboarding comes up.
xcrun simctl launch "$udid" "$bundle" -onboardingDone YES -uitestNoRoom YES -uitestStill YES -uitestNoHints YES \
  > /dev/null

lifted=no
while (($(date +%s) - started < limit)); do
  if grep -q "splash lifting" "$lines"; then
    lifted=yes
    break
  fi
  sleep 2
done
kill "$stream" 2>/dev/null
wait "$stream" 2>/dev/null
rm -f "$lines"
xcrun simctl terminate "$udid" "$bundle" 2>/dev/null
echo "Warm-up: splash lifted $lifted after $(($(date +%s) - started)) s"
