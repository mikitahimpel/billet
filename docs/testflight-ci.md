# TestFlight from GitHub Actions

`.github/workflows/testflight.yml` archives the app, checks the archive and uploads it to
TestFlight. It runs only when started by hand, and each run waits for the owner's approval. What
each step does is in the workflow.

```sh
gh workflow run testflight.yml --ref main                    # a test build, dev server
gh workflow run testflight.yml --ref main -f server=prod     # the App Store candidate
gh workflow run testflight.yml --ref main -f labs=true       # the owner's build with Settings > Labs
gh workflow run testflight.yml --ref main -f build=20 -f commit=4e2684c   # a hotfix from main
```

The run summary ends with `build <number>: <state>`; `VALID` means testers can install it. Never
submit a Labs build or a `dev` build for App Review.

## Secrets

The secrets stay in Proton Pass, listed in `.env.pass.testflight`; a run resolves them itself
([`.github/actions/proton-pass-env`](../.github/actions/proton-pass-env/action.yml)). The
`testflight` environment holds one secret, `PROTON_PASS_PERSONAL_ACCESS_TOKEN`: a read-only token
for the vault that file names (`Ourio`). The owner runs `scripts/ci-token.sh testflight` to create it
(or renew it; it lasts a year) and to set the environment's rules (owner approval, runs only from
`main`). To rotate the key: put the new key in the Proton Pass item, start a run, then revoke the
old key in App Store Connect. A vault added to `.env.pass.testflight` needs the script run again.

`SENTRY_IOS_DSN` and `SENTRY_AUTH_TOKEN` (item `Sentry` in the vault `Ourio`) are optional. The
first is built into the app as `BILLET_SENTRY_DSN`, so the build sends crash reports
([analytics.md](analytics.md#crashes)); the second uploads the archive's dSYMs to the Sentry
project `ios`. Without them the build reports nothing and the upload step only says so. The run
summary says `Crash reports: on` or `off`.

## Set up once, by hand

Apple has no API for these:

- A **Team** App Store Connect API key with the **Admin** role (App Store Connect → Users and
  Access → Integrations → Team Keys). A lesser role fails with "No signing certificate" or "Cloud
  signing permission error". Apple lets you download the `.p8` once.
- The App IDs `com.ourio.app`, `.widget`, `.notification-service`, `.share`, the app group
  `group.com.ourio.app` and their capabilities (App Groups, Push Notifications, Sign in with Apple,
  Associated Domains). "No profiles for 'com.ourio.app…'" on a run means one is missing.

## Development certificates

Each run signs with a new development certificate and revokes it at the end. If an archive fails
with "Choose a certificate to revoke", runs killed early left some behind: list them with
`node apps/ios/scripts/testflight/asc.ts certificates` (needs the `ASC_*` key) and revoke the
"Created via API" development ones on developer.apple.com. Keep every Distribution certificate.
