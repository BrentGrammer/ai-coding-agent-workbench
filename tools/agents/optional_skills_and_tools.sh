# Optional skills and tools. Present only on the optional-skills-tools branch.
# Thin main sources this file when it exists.

INSTALL_MATT_POCOCK_SKILLS="${INSTALL_MATT_POCOCK_SKILLS:-false}"
INSTALL_PI_WEB_SEARCH="${INSTALL_PI_WEB_SEARCH:-false}"
INSTALL_GH="${INSTALL_GH:-false}"
OPTIONAL_SKILL_OR_TOOL_FLAG_WAS_PASSED=false
PROMPT_INSTRUCTION_COPY=false

optional_skill_and_tool_flags_for_usage() {
  printf '%s' " [--prompt-instruction-copy] [--matt-pocock-skills] [--pi-web-search] [--gh] [--full]"
}

turn_on_all_optional_skills_and_tools() {
  INSTALL_MATT_POCOCK_SKILLS=true
  INSTALL_PI_WEB_SEARCH=true
  INSTALL_GH=true
}

turn_on_optional_skill_or_tool() {
  case "$1" in
    --prompt-instruction-copy)
      PROMPT_INSTRUCTION_COPY=true
      return 0
      ;;
  esac
  OPTIONAL_SKILL_OR_TOOL_FLAG_WAS_PASSED=true
  case "$1" in
    --matt-pocock-skills) INSTALL_MATT_POCOCK_SKILLS=true ;;
    --pi-web-search) INSTALL_PI_WEB_SEARCH=true ;;
    --gh) INSTALL_GH=true ;;
    --full) turn_on_all_optional_skills_and_tools ;;
    *) return 1 ;;
  esac
  return 0
}

remember_selected_skills_and_tools() {
  if [ "$OPTIONAL_SKILL_OR_TOOL_FLAG_WAS_PASSED" != true ]; then
    turn_on_all_optional_skills_and_tools
  fi
}

copyMissingProjectInstructions() {
  local ask_again="${1:-false}"
  local instruction_files=(AGENTS.md CLAUDE.md)
  local missing_instruction_files=()
  local instruction_file

  for instruction_file in "${instruction_files[@]}"; do
    if [ ! -e "$WORKSPACE_ROOT_DIR/$instruction_file" ] && [ ! -L "$WORKSPACE_ROOT_DIR/$instruction_file" ]; then
      missing_instruction_files+=("$instruction_file")
    fi
  done

  if [ "${#missing_instruction_files[@]}" -eq 0 ]; then
    return
  fi

  local workspace_path_hash
  workspace_path_hash="$(workspacePathHash "$WORKSPACE_ROOT_DIR")"
  local instruction_copy_directory="$HOME/.local/state/agent-workbench/instruction-copy"
  local instruction_copy_file="$instruction_copy_directory/$workspace_path_hash"
  local instruction_choice=""

  if [ "$ask_again" != true ] && [ -f "$instruction_copy_file" ]; then
    local saved_workspace_path
    local saved_instruction_choice
    saved_workspace_path="$(sed -n '1p' "$instruction_copy_file")"
    saved_instruction_choice="$(sed -n '2p' "$instruction_copy_file")"

    if [ "$saved_workspace_path" = "$WORKSPACE_ROOT_DIR" ]; then
      case "$saved_instruction_choice" in
        copy|skip)
          instruction_choice="$saved_instruction_choice"
          ;;
      esac
    fi
  fi

  local remember_choice=false
  if [ -z "$instruction_choice" ]; then
    echo "Missing project instruction files: ${missing_instruction_files[*]}"
    echo "Project root: $WORKSPACE_ROOT_DIR"
    echo "Copying writes these files to this folder on your hard drive."
    echo "A file that already exists is left unchanged."
    echo "1. Copy the missing files to this project root once."
    echo "2. Copy the missing files to this project root and remember this choice."
    echo "3. Do not copy the files this time."
    echo "4. Do not copy the files and remember this choice."

    local selected_choice
    while true; do
      if ! read -r -p "Choose 1, 2, 3, or 4: " selected_choice; then
        echo "No project instruction files were copied."
        return
      fi

      case "$selected_choice" in
        1)
          instruction_choice="copy"
          break
          ;;
        2)
          instruction_choice="copy"
          remember_choice=true
          break
          ;;
        3)
          instruction_choice="skip"
          break
          ;;
        4)
          instruction_choice="skip"
          remember_choice=true
          break
          ;;
        *)
          echo "Enter 1, 2, 3, or 4."
          ;;
      esac
    done
  fi

  if [ "$remember_choice" = true ]; then
    mkdir -p "$instruction_copy_directory"
    printf '%s\n%s\n' "$WORKSPACE_ROOT_DIR" "$instruction_choice" > "$instruction_copy_file"
  fi

  if [ "$instruction_choice" = "skip" ]; then
    echo "Project instruction files were not copied."
    return
  fi

  for instruction_file in "${missing_instruction_files[@]}"; do
    cp "$WORKBENCH_ROOT/$instruction_file" "$WORKSPACE_ROOT_DIR/$instruction_file"
  done

  echo "Copied project instruction files to $WORKSPACE_ROOT_DIR: ${missing_instruction_files[*]}"
}

skill_directories_for_sandbox() {
  case "$SANDBOX_NAME" in
    claude-*) printf '%s\n' .claude/skills ;;
    codex-*|cline-*|muse-*|pi-*) printf '%s\n' .agents/skills ;;
    opencode-*) printf '%s\n' .config/opencode/skills ;;
    cursor-*) printf '%s\n' .cursor/skills ;;
    commandcode-*) printf '%s\n' .commandcode/skills ;;
    kilo-*) printf '%s\n' .kilo/skills ;;
    qwen-*) printf '%s\n' .qwen/skills ;;
    junie-*) printf '%s\n' .junie/skills ;;
    grok-*) printf '%s\n' .grok/skills ;;
    antigravity-*) printf '%s\n' .gemini/antigravity-cli/skills ;;
    devin-*) printf '%s\n' .config/devin/skills ;;
    herdr-*) printf '%s\n' .claude/skills .agents/skills .config/opencode/skills .cursor/skills ;;
    *) return 1 ;;
  esac
}

install_matt_pocock_skills() {
  [ "$INSTALL_MATT_POCOCK_SKILLS" = true ] || return 0
  local skill_directories
  if ! skill_directories="$(skill_directories_for_sandbox)"; then
    echo "WARN: No skills folder is known for sandbox $SANDBOX_NAME." >&2
    return 0
  fi

  echo "Installing Matt Pocock skills..."
  local skills_archive
  skills_archive="$(mktemp)"
  # macOS tar adds ._ metadata files unless this is set.
  COPYFILE_DISABLE=1 tar -czf "$skills_archive" -C "$WORKBENCH_ROOT/tools/skills/matt-pocock" .
  install_file_into_sandbox "$skills_archive" /home/agent/.cache/workbench-skills.tar.gz
  rm -f "$skills_archive"

  local skill_directory
  for skill_directory in $skill_directories; do
    sbx exec "$SANDBOX_NAME" bash -c "
set -euo pipefail
mkdir -p \"\$HOME/$skill_directory\"
tar -xzf \"\$HOME/.cache/workbench-skills.tar.gz\" -C \"\$HOME/$skill_directory\"
"
  done
}

install_gh() {
  [ "$INSTALL_GH" = true ] || return 0
  echo "Installing gh..."
  sbx policy allow network --sandbox "$SANDBOX_NAME" github.com:443
  sbx policy allow network --sandbox "$SANDBOX_NAME" api.github.com:443
  sbx policy allow network --sandbox "$SANDBOX_NAME" objects.githubusercontent.com:443
  sbx policy allow network --sandbox "$SANDBOX_NAME" release-assets.githubusercontent.com:443
  sbx exec "$SANDBOX_NAME" bash -lc '
set -euo pipefail
source /etc/sandbox-persistent.sh 2>/dev/null || true
gh_version=2.108.0
if ! gh --version 2>/dev/null | grep -q "gh version $gh_version"; then
  case "$(uname -m)" in
    aarch64|arm64) gh_arch="arm64" ;;
    x86_64|amd64) gh_arch="amd64" ;;
    *) echo "ERROR: Unsupported architecture for gh: $(uname -m)" >&2; exit 1 ;;
  esac
  gh_tmp="$(mktemp -d)"
  gh_release="gh_${gh_version}_linux_${gh_arch}"
  curl -fsSL "https://github.com/cli/cli/releases/download/v${gh_version}/${gh_release}.tar.gz" \
    -o "$gh_tmp/gh.tar.gz"
  tar -xzf "$gh_tmp/gh.tar.gz" -C "$gh_tmp"
  sudo install -m 755 "$gh_tmp/$gh_release/bin/gh" /usr/local/bin/gh
  rm -rf "$gh_tmp"
fi
gh --version
'
  sbx exec "$SANDBOX_NAME" bash -lc '
set -euo pipefail
source /etc/sandbox-persistent.sh 2>/dev/null || true
cat > "$HOME/.gh-login-reminder.sh" <<'"'"'REMINDER'"'"'
if ! gh auth status >/dev/null 2>&1 || ! gh api user --jq .login >/dev/null 2>&1; then
  printf "\nGitHub access is not ready. gh needs it.\nRun once in this sandbox: gh auth login\nChoose HTTPS.\n\n"
fi
REMINDER
mkdir -p "$HOME/.local/bin"
cat > "$HOME/.local/bin/gh-workbench-check" <<'"'"'CHECK'"'"'
#!/usr/bin/env bash
set -euo pipefail
gh auth status
login="$(gh api user --jq .login)"
printf "GitHub access is ready for %s.\n" "$login"
CHECK
chmod 755 "$HOME/.local/bin/gh-workbench-check"
if [ -f "$HOME/.bashrc" ]; then
  awk "
    /gh-login-reminder.sh/ { skip=1; next }
    skip && /^fi\$/ { skip=0; next }
    skip { next }
    { print }
  " "$HOME/.bashrc" > "$HOME/.bashrc.tmp" && mv "$HOME/.bashrc.tmp" "$HOME/.bashrc"
fi
cat >> "$HOME/.bashrc" <<'"'"'HOOK'"'"'

if [[ $- == *i* ]] && [ -t 1 ] && [ -f "$HOME/.gh-login-reminder.sh" ]; then
  bash "$HOME/.gh-login-reminder.sh"
fi
HOOK
'
}

# Pi has no built-in web search. pi-web-access uses Exa's backend by default,
# so only Pi sandboxes may reach Exa.
install_pi_web_search() {
  [ "$INSTALL_PI_WEB_SEARCH" = true ] || return 0
  case "$SANDBOX_NAME" in
    pi-*) ;;
    *) return 0 ;;
  esac
  sbx policy allow network --sandbox "$SANDBOX_NAME" mcp.exa.ai:443
  sbx policy allow network --sandbox "$SANDBOX_NAME" auth.exa.ai:443
  echo "Installing pi-web-access for Pi web search..."
  sbx exec "$SANDBOX_NAME" bash -lc '
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
if grep -q pi-web-access "$HOME/.pi/agent/settings.json" 2>/dev/null; then
  echo "pi-web-access already installed."
else
  pi install npm:pi-web-access@0.49.0 </dev/null || echo "WARN: Could not install pi-web-access for Pi." >&2
fi
'
}

install_selected_skills_and_tools() {
  remember_selected_skills_and_tools
  install_pi_web_search
  install_matt_pocock_skills
  install_gh
}
