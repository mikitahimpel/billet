#!/usr/bin/env bash
# Copies a GitHub environment's secrets from Proton Pass, and sets the environment's rules. Run by
# the owner on the Mac where `pp` and `gh` are logged in. Values go through a pipe into
# `gh secret set` and are never printed or passed as arguments.
#
#   scripts/sync-secrets.sh prod|testflight [--dry-run]
#
# prod: .env.pass.release, for the deploy workflow. The pp session must reach the prod vault (the
#   owner's own login, not the agents' session; docs/alchemy.md#deploy-workflow).
# testflight: .env.pass.testflight, for testflight.yml. Runs need the owner's approval and come
#   only from main.
set -euo pipefail

repo=mikitahimpel/billet
owner=mikitahimpel
root=$(cd "$(dirname "$0")/.." && pwd)

env_name=${1:-}
dry_run=0
case "${2:-}" in
  "") ;;
  --dry-run) dry_run=1 ;;
  *) echo "usage: $0 prod|testflight [--dry-run]" >&2; exit 2 ;;
esac

# Optional names may be missing from Proton Pass (prod's first deploy runs without them).
case "$env_name" in
  prod)
    env_file="$root/.env.pass.release"
    optional=" ACCESS_TEAM_DOMAIN ACCESS_AUD ACCESS_AGENT_AUD TMDB_TOKEN API_DOMAIN"
    optional+=" SENTRY_WORKER_DSN SENTRY_AUTH_TOKEN "
    ;;
  testflight)
    env_file="$root/.env.pass.testflight"
    optional=" SENTRY_IOS_DSN SENTRY_AUTH_TOKEN "
    ;;
  *) echo "usage: $0 prod|testflight [--dry-run]" >&2; exit 2 ;;
esac

names=$(grep -E '^[A-Za-z_][A-Za-z0-9_]*=' "$env_file" | cut -d= -f1)

if [ "$dry_run" = 1 ]; then
  echo "Would copy into the GitHub environment '$env_name' of $repo:"
  printf '  %s\n' $names
  exit 0
fi

command -v pp >/dev/null || { echo "pp (Proton Pass CLI) is not installed" >&2; exit 1; }
command -v gh >/dev/null || { echo "gh is not installed" >&2; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "gh is not logged in: run gh auth login" >&2; exit 1; }

export PROTON_PASS_AGENT_REASON="${PROTON_PASS_AGENT_REASON:-sync secrets to GitHub environment $env_name}"

protect_testflight() {
  local owner_id
  owner_id=$(gh api "users/$owner" --jq .id)
  gh api -X PUT "repos/$repo/environments/testflight" --input - >/dev/null <<JSON
{"reviewers": [{"type": "User", "id": $owner_id}],
 "deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}}
JSON
  local policies
  policies=$(gh api "repos/$repo/environments/testflight/deployment-branch-policies" \
    --jq '.branch_policies[].name')
  if ! grep -qx main <<<"$policies"; then
    gh api -X POST "repos/$repo/environments/testflight/deployment-branch-policies" \
      -f name=main -f type=branch >/dev/null
  fi
  echo "testflight: the owner approves each run; runs come only from main"
}

if [ "$env_name" = testflight ]; then protect_testflight; fi

skipped=""
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

for name in $names; do
  # One reference per run, so an item that does not exist yet fails only its own variable.
  grep -E "^$name=" "$env_file" > "$tmp/one.env"
  # The variable name is the only text in the command string; the value stays in the environment.
  if pp run --env-file "$tmp/one.env" -- sh -c \
    "test -n \"\$$name\" || exit 1
     printf %s \"\$$name\" | gh secret set $name --env $env_name --repo $repo" 2>/dev/null; then
    echo "set $name"
  elif [ "${optional#* $name }" != "$optional" ]; then
    skipped="$skipped $name"
  else
    echo "failed: $name is required and did not resolve or could not be set" >&2
    exit 1
  fi
done

if [ -n "$skipped" ]; then echo "Skipped (item not in Proton Pass yet):$skipped"; fi
echo
echo "Secrets in the environment '$env_name' (names only):"
gh secret list --env "$env_name" --repo "$repo"
