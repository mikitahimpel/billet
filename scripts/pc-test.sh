#!/bin/bash
# Runs the backend and the pure Swift package tests on the owner's PC (`ssh pc`, Linux) instead of
# the shared Mac, with no Mac build lock. Docs: docs/testflight-ci.md#tests-on-the-pc.
#
#   scripts/pc-test.sh [<worktree-dir>|<git-ref>] [--backend|--swift|--all]
#
# With no target it runs the current worktree. A directory is rsynced as it stands, uncommitted
# changes included; a git ref is exported with `git archive`. Default suite: --all.
#   --backend  `nix run .#test-backend` (scripts/checks.sh backend)
#   --swift    `nix run .#test-swift` (scripts/checks.sh swift)
#
# Streams the output; exit 0 when every check passed, 1 when one failed, 2 on bad use or no PC.
# One backend run and one Swift run at a time on the PC: a second caller of the same suite queues.
# Environment: PC_HOST (default `pc`).
set -euo pipefail

host=${PC_HOST:-pc}
target=.
suite=--all
for argument in "$@"; do
  case $argument in
  --backend | --swift | --all) suite=$argument ;;
  -h | --help)
    sed -n '2,15p' "$0"
    exit 0
    ;;
  --*)
    echo "pc-test: unknown option $argument" >&2
    exit 2
    ;;
  *) target=$argument ;;
  esac
done

repo=$(git rev-parse --show-toplevel)
if [[ -d $target ]]; then
  source_dir=$(cd "$target" && pwd -P)
  name=$(basename "$source_dir")
  ref=
else
  git -C "$repo" rev-parse --verify --quiet "$target^{commit}" >/dev/null || {
    echo "pc-test: $target is neither a directory nor a git ref" >&2
    exit 2
  }
  name=$(echo "$target" | tr -c 'A-Za-z0-9._-\n' '-')
  ref=$target
fi
remote="billet-ci/$name"

ssh -o BatchMode=yes -o ConnectTimeout=10 "$host" "mkdir -p '$remote'" || {
  echo "pc-test: cannot reach $host" >&2
  exit 2
}

started=$(date +%s)
echo "== sync $name -> $host:$remote"
excludes=(--exclude .git --exclude node_modules --exclude DerivedData --exclude .build
  --exclude .turbo --exclude '.env' --exclude '.env.local' --exclude '*.xcodeproj')
if [[ -n $ref ]]; then
  stage="billet-ci/.stage-$name"
  ssh "$host" "rm -rf '$stage' && mkdir -p '$stage'"
  git -C "$repo" archive "$ref" | ssh "$host" "tar -x -C '$stage'"
  ssh "$host" "rsync -a --delete ${excludes[*]} '$stage/' '$remote/' && rm -rf '$stage'"
else
  rsync -a --delete "${excludes[@]}" "$source_dir/" "$host:$remote/"
fi
echo "synced in $(($(date +%s) - started))s"

# The PC's tools and checks come from flake.nix (`nix run .#test-backend`, `.#test-swift`, which
# run scripts/checks.sh). Only the two flake files are copied, so Nix doesn't copy the whole
# worktree into its store. The out link keeps the tools from the PC's weekly garbage collection,
# which would otherwise mean a fresh Swift download.
flake="billet-ci/.flake-$name"
env_link="billet-ci/.pc-env-$name"
echo "== tools from flake.nix"
ssh "$host" "mkdir -p '$flake' && cp '$remote/flake.nix' '$remote/flake.lock' '$flake/' \
  && nix build --quiet 'path:./$flake#pc-env' --out-link '$env_link'" || {
  echo "pc-test: cannot build the tools from flake.nix on $host" >&2
  exit 2
}

# Runs on the PC. Locks keep one backend and one Swift run at a time (11 GB, 12 cores, and the
# GPU queue in ~/billet-gpu is not ours to starve).
run_remote() {
  ssh "$host" bash -s -- "$remote" "$name" "$suite" "$flake" <<'REMOTE'
set -uo pipefail
cd "$HOME/$1"
name=$2
suite=$3
flake="path:$HOME/$4"
status=0

queue() { # lock-name
  exec 9>"$HOME/billet-ci/.lock-$1"
  flock -n 9 || { echo "== waiting for another $1 run on the PC"; flock 9; }
}

backend() {
  queue backend
  # Temporary files in memory: on the PC's disk the platform suite took twice as long and one test
  # timed out. Set for this command only; the Swift suite after it must not see the removed folder.
  local tmp="/dev/shm/billet-ci-$name"
  mkdir -p "$tmp"
  CI=1 TMPDIR="$tmp" npm_config_store_dir="$HOME/billet-ci/.pnpm-store" \
    nix run "$flake#test-backend" || status=1
  rm -rf "$tmp"
}

swift_suite() {
  queue swift
  nix run "$flake#test-swift" || status=1
}

[[ $suite == --backend || $suite == --all ]] && backend
[[ $suite == --swift || $suite == --all ]] && swift_suite
exit $status
REMOTE
}

status=0
run_remote || status=$?
echo "== pc-test $name $suite: $([[ $status == 0 ]] && echo passed || echo FAILED) in $(($(date +%s) - started))s"
exit $((status == 0 ? 0 : 1))
