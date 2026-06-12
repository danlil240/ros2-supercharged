#!/usr/bin/env bash
# ============================================================================
#  ros2-supercharged installer
#  - With Oh-My-Zsh: symlinks the plugin into $ZSH_CUSTOM/plugins and reminds
#    you to add it to your plugins=( ... ) list.
#  - Without OMZ: appends a `source` line to your ~/.zshrc (idempotent).
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
PLUGIN_NAME="ros2-supercharged"
ENTRY="${SCRIPT_DIR}/${PLUGIN_NAME}.plugin.zsh"

c_green=$'\033[92m'; c_yellow=$'\033[93m'; c_red=$'\033[91m'; c_reset=$'\033[0m'
info() { printf "${c_green}::${c_reset} %s\n" "$*"; }
warn() { printf "${c_yellow}!${c_reset} %s\n" "$*"; }
err()  { printf "${c_red}✗${c_reset} %s\n" "$*" >&2; }

[[ -f "$ENTRY" ]] || { err "Cannot find ${ENTRY}"; exit 1; }

# --- dependency checks ------------------------------------------------------
command -v zsh >/dev/null 2>&1 || { err "zsh is required."; exit 1; }
if ! command -v fzf >/dev/null 2>&1; then
  warn "fzf is not installed. Interactive pickers will be unavailable until you install it:"
  warn "    sudo apt install fzf      # or: https://github.com/junegunn/fzf"
fi
command -v ros2 >/dev/null 2>&1 || warn "ros2 not found on PATH (fine if you source it later)."

ZSHRC="${ZDOTDIR:-$HOME}/.zshrc"

# --- Oh-My-Zsh path ---------------------------------------------------------
OMZ_CUSTOM="${ZSH_CUSTOM:-${ZSH:-$HOME/.oh-my-zsh}/custom}"
if [[ -d "${ZSH:-$HOME/.oh-my-zsh}" ]]; then
  mkdir -p "${OMZ_CUSTOM}/plugins"
  target="${OMZ_CUSTOM}/plugins/${PLUGIN_NAME}"
  if [[ -e "$target" && ! -L "$target" ]]; then
    warn "${target} already exists and is not a symlink; leaving it untouched."
  else
    ln -sfn "$SCRIPT_DIR" "$target"
    info "Linked ${target} -> ${SCRIPT_DIR}"
  fi
  info "Now add '${PLUGIN_NAME}' to your plugins list in ${ZSHRC}:"
  echo "    plugins=( ... ${PLUGIN_NAME} )"
  info "Then restart your shell or run: source ${ZSHRC}"
  exit 0
fi

# --- plain zsh path ---------------------------------------------------------
SOURCE_LINE="source \"${ENTRY}\""
if [[ -f "$ZSHRC" ]] && grep -qF "$ENTRY" "$ZSHRC"; then
  info "${ZSHRC} already sources ros2-supercharged. Nothing to do."
else
  {
    echo ""
    echo "# ros2-supercharged"
    echo "$SOURCE_LINE"
  } >> "$ZSHRC"
  info "Added source line to ${ZSHRC}."
fi
info "Restart your shell or run: source ${ZSHRC}"
