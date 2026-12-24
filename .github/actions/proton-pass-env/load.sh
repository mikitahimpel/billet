#!/usr/bin/env bash
# Run by action.yml. The token and the values never reach an argument list or the log: values go
# from pass-cli into $GITHUB_ENV, each line masked first. The session lives in this run's temp
# directory and is logged out before the step ends, so later steps get the values, not the vault.
set -euo pipefail

if [ -z "${PROTON_PASS_PERSONAL_ACCESS_TOKEN:-}" ]; then
  echo "::error::PROTON_PASS_PERSONAL_ACCESS_TOKEN is not set in this environment."
  exit 1
fi

install_pass_cli() {
  local platform sha
  case "$(uname -s)-$(uname -m)" in
    Linux-x86_64)
      platform=linux-x86_64
      sha=$PASS_CLI_SHA256_LINUX_X86_64
      ;;
    Darwin-arm64)
      platform=macos-aarch64
      sha=$PASS_CLI_SHA256_MACOS_AARCH64
      ;;
    *)
      echo "::error::No pinned pass-cli for $(uname -s) $(uname -m)."
      exit 1
      ;;
  esac
  pass_cli="$RUNNER_TEMP/pass-cli"
  curl -fsSL -o "$pass_cli" \
    "https://proton.me/download/pass-cli/$PASS_CLI_VERSION/pass-cli-$platform"
  if ! echo "$sha  $pass_cli" | shasum -a 256 -c - >/dev/null; then
    echo "::error::pass-cli $PASS_CLI_VERSION does not match its pinned checksum."
    exit 1
  fi
  chmod +x "$pass_cli"
}

# The session key stays in this process's environment (key provider `env`), not on disk.
log_in() {
  export PROTON_PASS_SESSION_DIR="$RUNNER_TEMP/proton-pass-session"
  export PROTON_PASS_KEY_PROVIDER=env
  PROTON_PASS_ENCRYPTION_KEY="$(openssl rand -hex 32)"
  export PROTON_PASS_ENCRYPTION_KEY
  echo "::add-mask::$PROTON_PASS_ENCRYPTION_KEY"
  "$pass_cli" login >/dev/null
  trap log_out EXIT
}

log_out() {
  "$pass_cli" logout >/dev/null 2>&1 || "$pass_cli" logout --force >/dev/null 2>&1 || true
  rm -rf "$PROTON_PASS_SESSION_DIR"
}

# Every line of a value is masked on its own: GitHub matches masks line by line, and a key file
# spans several.
export_value() {
  local name=$1 value=$2 line delimiter
  while IFS= read -r line; do
    if [ -n "$line" ]; then echo "::add-mask::$line"; fi
  done <<<"$value"
  delimiter="EOF_$(openssl rand -hex 16)"
  {
    echo "$name<<$delimiter"
    printf '%s\n' "$value"
    echo "$delimiter"
  } >>"$GITHUB_ENV"
}

load_env_file() {
  local name reference value error_file
  error_file="$RUNNER_TEMP/pass-cli-error"
  while IFS='=' read -r name reference; do
    case "$reference" in
      pass://*) ;;
      *) continue ;;
    esac
    if value=$("$pass_cli" item view "$reference" 2>"$error_file"); then
      export_value "$name" "$value"
      echo "$name loaded"
    else
      # pass-cli's reason names the vault or item it couldn't find, never a value.
      echo "$name not found in Proton Pass; left unset ($(head -n 1 "$error_file" | cut -c1-200))"
    fi
  done < <(grep -E '^[A-Za-z_][A-Za-z0-9_]*=' "$ENV_FILE")
}

install_pass_cli
log_in
load_env_file
