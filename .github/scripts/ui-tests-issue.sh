#!/bin/bash
# Keeps one open issue for red scheduled UI-test runs: a red run opens it, or comments on it when it is already
# open; the next green run closes it. A run that did not finish leaves it as it is.
# Usage: ui-tests-issue.sh <the app job's result> <the run's URL> <assignee>. Needs GH_TOKEN with issues: write.
set -euo pipefail

readonly TITLE="Scheduled UI tests are red"
readonly LABEL="area:ci"
result=$1
run=$2
assignee=$3

open_issue() {
  gh issue list --label "$LABEL" --state open --search "\"$TITLE\" in:title" --json number,title \
    --jq "[.[] | select(.title == \"$TITLE\")][0].number // \"\""
}

body() {
  cat <<EOF
The scheduled UI tests (\`OurioUITests\`) failed on main: $run

Read the failures in the run's \`App tests (Simulator)\` step, and the screenshots in its \`app-tests-log\`
artifact (\`app-tests.xcresult\`). Run one locally with
\`nix run .#test-ios -- --app -only-testing:OurioUITests/<Class>\`.

Each red scheduled run comments here; the next green one closes this issue.
EOF
}

issue=$(open_issue)
case $result in
  failure)
    if [ -n "$issue" ]; then
      gh issue comment "$issue" --body "Still red: $run"
    else
      gh issue create --title "$TITLE" --label "$LABEL" --assignee "$assignee" --body "$(body)"
    fi
    ;;
  success)
    if [ -n "$issue" ]; then
      gh issue close "$issue" --comment "Green again: $run"
    fi
    ;;
  *)
    echo "The UI tests did not finish ($result); the issue is left as it is."
    ;;
esac
