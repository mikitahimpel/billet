# CI

What runs where, and who answers for it. Workflows live in `.github/workflows`; the iOS steps are
`scripts/checks.sh`, which `nix run .#test-ios` runs on a Mac too.

## iOS (`ios.yml`)

macOS runners (`xcode-27`: 3 CPUs, 7 GB) are few and shared, so each event runs only what it needs.

| Event | Swift packages | Unit tests (`OurioTests`, `OurioWidgetsTests`) | UI tests (`OurioUITests`) |
| --- | --- | --- | --- |
| Pull request | yes | the ones the change can reach (Warmbuild) | no |
| Push to main | yes | all | no |
| Schedule, every 3 hours | no | no | all, when main changed |
| By hand (`workflow_dispatch`) | yes | all | all |

A test target whose built products already passed is skipped on any event (Warmbuild's test
cache); dispatch with `full-tests` to run it anyway.

### Scheduled UI tests

- The schedule starts at minute 17 of every third hour (UTC). A Linux job
  (`.github/scripts/ui-tests-due.sh`) compares main with the commit the last finished scheduled run
  tested, over the workflow's own path filter; with no iOS change since, the run ends there and no
  Mac is taken.
- The owner answers for red scheduled runs. A red run opens the issue "Scheduled UI tests are red"
  (label `area:ci`, assigned to the owner), or comments on it when it is open: there is never more
  than one. The next green scheduled run closes it (`.github/scripts/ui-tests-issue.sh`). A job that
  timed out counts as red; a cancelled run leaves the issue as it is.
- To test a fix before the next slot: `gh workflow run ios.yml --ref main` runs every test, UI tests
  included, and holds a runner for about an hour. A single class runs locally with
  `nix run .#test-ios -- --app -only-testing:OurioUITests/<Class>`.
- A main commit that broke a UI test shows up in the next scheduled run, up to 3 hours later; the
  issue's run link names the commit it tested.

### Limits

Each test is capped in `scripts/checks.sh` (180 s, up to 300 s where a test asks for more). The
`App tests (Simulator)` step is capped at 58 minutes and the job at 75, from the runs on main in
December 2026 (`ios.yml` says how they were set).
