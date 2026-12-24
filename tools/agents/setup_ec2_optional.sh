#!/usr/bin/env bash
set -euo pipefail

GH_VERSION=2.108.0

export NPM_CONFIG_PREFIX="$HOME/.local/npm"
export PATH="$HOME/.local/npm/bin:$HOME/.local/bin:$HOME/.grok/bin:$HOME/.antigravity/bin:$PATH"

mkdir -p "$HOME/.local/lib"

# The wrapper takes the gh name and hands the real binary a
# fresh GitHub App token per call, so no login is stored.
gh_dir="$HOME/.local/lib/gh"
if ! "$gh_dir/bin/gh" --version 2>/dev/null | grep -q "gh version $GH_VERSION "; then
  gh_tmp="$(mktemp -d)"
  gh_release="gh_${GH_VERSION}_linux_arm64"
  curl -fsSL "https://github.com/cli/cli/releases/download/v${GH_VERSION}/${gh_release}.tar.gz" \
    -o "$gh_tmp/gh.tar.gz"
  tar -xzf "$gh_tmp/gh.tar.gz" -C "$gh_tmp"
  rm -rf "$gh_dir"
  mv "$gh_tmp/$gh_release" "$gh_dir"
  rm -rf "$gh_tmp"
fi
install -m 755 "$REPO_DIR/infra/aws/runtime/gh-with-app-token" "$HOME/.local/bin/gh"
"$gh_dir/bin/gh" --version

echo "Installing Matt Pocock skills for Claude Code, Codex, OpenCode, Cursor, Cline, Muse, and Pi..."
for skill_directory in .claude/skills .agents/skills .config/opencode/skills .cursor/skills; do
  mkdir -p "$HOME/$skill_directory"
  cp -R "$REPO_DIR/tools/skills/matt-pocock/." "$HOME/$skill_directory/"
done
