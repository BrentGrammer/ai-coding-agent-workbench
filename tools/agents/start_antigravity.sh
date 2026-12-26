#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/local_workspace.sh"
source "$SCRIPT_DIR/sandbox_bootstrap.sh"
antigravity_command="agy"
workspace_args=()
for arg in "$@"; do
  if [ "$arg" = "-y" ] || [ "$arg" = "--yolo" ]; then
    antigravity_command="agy --dangerously-skip-permissions"
  else
    workspace_args+=("$arg")
  fi
done

configureLocalWorkspace ${workspace_args[@]+"${workspace_args[@]}"}
SANDBOX_NAME="antigravity-$SANDBOX_WORKSPACE_NAME"

allow_antigravity_network() {
  allow_system_update_network
  local host
  for host in \
    antigravity.google:443 \
    "*.antigravity.google:443" \
    antigravity-cli-auto-updater-974169037036.us-central1.run.app:443 \
    accounts.google.com:443 \
    oauth2.googleapis.com:443 \
    generativelanguage.googleapis.com:443 \
    cloudcode-pa.googleapis.com:443 \
    storage.googleapis.com:443 \
    daily-cloudcode-pa.googleapis.com:443 \
    play.googleapis.com:443 \
    www.googleapis.com:443 \
    antigravity-unleash.goog:443 \
    playwright-verizon.azureedge.net:443 \
    *.googleusercontent.com:443
  do
    sbx policy allow network --sandbox "$SANDBOX_NAME" "$host"
  done
}

install_antigravity() {
  sbx exec "$SANDBOX_NAME" bash -c '
set -euo pipefail
if ! command -v agy >/dev/null 2>&1; then
  curl -fsSL https://antigravity.google/cli/install.sh | bash
fi
'
}

runSandboxHarness allow_antigravity_network install_antigravity false "$antigravity_command"
