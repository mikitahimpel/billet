#!/usr/bin/env bash
# Uploads the source maps of the Worker bundle the last deploy built to the Sentry project
# `worker`, under SENTRY_RELEASE, as `app:///<file>`: the release and the names the Worker's crash
# reports carry (packages/backend/platform/src/crash-reports.ts), so their stacks come back as the
# TypeScript source. Run after `alchemy deploy --stage <stage>`, with the same SENTRY_RELEASE.
#
#   scripts/upload-worker-source-maps.sh dev|prod
#
# Without SENTRY_AUTH_TOKEN or SENTRY_RELEASE it uploads nothing and says so.
set -euo pipefail

stage=${1:-}
case "$stage" in
  dev | prod) ;;
  *) echo "usage: $0 dev|prod" >&2; exit 2 ;;
esac

root=$(cd "$(dirname "$0")/.." && pwd)
stack=${ALCHEMY_STACK:-ourio}
# Where Alchemy writes the `Api` Worker's bundle: .alchemy/bundles/<stack>-<stage>-<resource>.
bundle="$root/.alchemy/bundles/$stack-$stage-Api"

if [ -z "${SENTRY_AUTH_TOKEN:-}" ] || [ -z "${SENTRY_RELEASE:-}" ]; then
  echo "No SENTRY_AUTH_TOKEN or SENTRY_RELEASE: no source maps uploaded."
  exit 0
fi
if ! compgen -G "$bundle/*.map" >/dev/null; then
  echo "No source maps in $bundle: deploy the stage first." >&2
  exit 1
fi

# The `assets` folder holds the admin panel's static files, which are not the Worker's code.
cd "$root"
pnpm exec sentry-cli sourcemaps upload \
  --org ourio \
  --project worker \
  --release "$SENTRY_RELEASE" \
  --url-prefix "app:///" \
  --ignore assets \
  "$bundle"
