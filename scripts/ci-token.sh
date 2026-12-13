#!/usr/bin/env bash
# Gives a GitHub environment its one secret: a read-only Proton Pass personal access token for the
# vaults its env file names (prod: Ourio Release; testflight: Ourio). A token with item grants only
# can't resolve pass://<vault>/<item> references: it doesn't see the vault, so every lookup fails.
# The workflow resolves the references at
# run time (.github/actions/proton-pass-env). Run by the owner on the Mac, in a terminal, after
# `pp admin login` (the owner's own session; each step asks for Touch ID) and with `gh` logged in.
# The token goes through a pipe into `gh secret set` and is
# never printed or passed as an argument.
#
#   scripts/ci-token.sh prod|testflight [--dry-run]
#
# prod: .env.pass.release, for deploy.yml. testflight: .env.pass.testflight, for testflight.yml;
#   runs need the owner's approval and come only from main.
# A first run creates the token; a later run renews it (the old one stops working at once) and
# grants any vault added to the env file since. Run it again before the token expires.
set -euo pipefail

repo=mikitahimpel/billet
owner=mikitahimpel
root=$(cd "$(dirname "$0")/.." && pwd)
# The longest expiry pass-cli offers.
expiration=1y

env_name=${1:-}
dry_run=0
case "${2:-}" in
  "") ;;
  --dry-run) dry_run=1 ;;
  *) echo "usage: $0 prod|testflight [--dry-run]" >&2; exit 2 ;;
esac

case "$env_name" in
  prod) env_file="$root/.env.pass.release" ;;
  testflight) env_file="$root/.env.pass.testflight" ;;
  *) echo "usage: $0 prod|testflight [--dry-run]" >&2; exit 2 ;;
esac
token_name="billet-ci-$env_name"

# Each distinct vault the env file references.
vaults=$(grep -E '^[A-Za-z_][A-Za-z0-9_]*=pass://' "$env_file" \
  | cut -d= -f2- | awk -F/ '{ print $3 }' | sort -u)

if [ "$dry_run" = 1 ]; then
  echo "Token '$token_name' for the GitHub environment '$env_name' of $repo, read-only on:"
  printf '%s\n' "$vaults" | awk '{ print "  vault " $0 }'
  exit 0
fi

# By full path: pp-admin is root's, in the system profile; ~/.local/bin is not.
pp_admin=/run/current-system/sw/bin/pp-admin
[ -x "$pp_admin" ] || { echo "pp admin is not set up on this Mac (pp.admin.enable)" >&2; exit 1; }
admin_pass() { "$pp_admin" "$@"; }
command -v gh >/dev/null || { echo "gh is not installed" >&2; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "gh is not logged in: run gh auth login" >&2; exit 1; }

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

# Prints the token's create or renew output, which holds the token, only into the pipe.
issue_token() {
  if admin_pass pat list | grep -qw -- "$token_name"; then
    admin_pass pat renew --personal-access-token-name "$token_name" --expiration "$expiration"
  else
    admin_pass pat create --name "$token_name" --expiration "$expiration"
  fi
}

store_token() {
  local token
  token=$(grep -oE 'pst_[^[:space:]"]+' | head -n 1)
  if [ -z "$token" ]; then
    echo "pass-cli printed no token for $token_name" >&2
    exit 1
  fi
  printf '%s' "$token" | gh secret set PROTON_PASS_PERSONAL_ACCESS_TOKEN --env "$env_name" \
    --repo "$repo"
}

# A grant the token already has fails; the listing at the end shows what it can read.
grant_vaults() {
  local vault
  while IFS= read -r vault; do
    if admin_pass pat access grant --personal-access-token-name "$token_name" \
      --vault-name "$vault" --role viewer >/dev/null 2>&1; then
      echo "granted vault $vault"
    else
      echo "not granted (already, or the vault is missing): $vault"
    fi
  done <<<"$vaults"
}

if [ "$env_name" = testflight ]; then protect_testflight; fi
issue_token | store_token
echo "set PROTON_PASS_PERSONAL_ACCESS_TOKEN in '$env_name' ($token_name, expires in $expiration)"
grant_vaults
echo
echo "What $token_name can read:"
admin_pass pat access list-access --personal-access-token-name "$token_name"
