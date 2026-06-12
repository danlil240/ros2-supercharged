#!/usr/bin/env zsh
# ============================================================================
#  ros2-supercharged
#  The fzf-powered ROS 2 productivity plugin for zsh.
#
#  A curated combination of the best ideas from:
#    - danlil240/ROS-Hacks
#    - farzadsw/oh-my-zsh-ros2-plugin
#    - Butakus/ros2-env
#
#  Repo: https://github.com/danlil240/ros2-supercharged
# ============================================================================

# Guard against double loading.
if [[ -n "${ROS2SC_LOADED:-}" ]]; then
  return 0
fi

# Only meaningful in zsh.
if [[ -z "${ZSH_VERSION:-}" ]]; then
  echo "[ros2-supercharged] This plugin requires zsh." >&2
  return 1
fi

# ---------------------------------------------------------------------------
# Resolve the plugin's own directory (zsh plugin standard).
# https://zdharma-continuum.github.io/Zsh-100-Commits-Club/Zsh-Plugin-Standard.html
# ---------------------------------------------------------------------------
0="${${ZERO:-${0:#$ZSH_ARGZERO}}:-${(%):-%N}}"
0="${${(M)0:#/*}:-$PWD/$0}"
typeset -g ROS2SC_DIR="${0:A:h}"
typeset -g ROS2SC_LIB_DIR="${ROS2SC_DIR}/lib"
typeset -g ROS2SC_COMPLETIONS_DIR="${ROS2SC_DIR}/completions"

# Version.
if [[ -f "${ROS2SC_DIR}/VERSION" ]]; then
  typeset -g ROS2SC_VERSION="$(<"${ROS2SC_DIR}/VERSION")"
else
  typeset -g ROS2SC_VERSION="unknown"
fi

# ---------------------------------------------------------------------------
# Load library modules, in order.
# ---------------------------------------------------------------------------
typeset -ga _ros2sc_modules=(
  config
  colors
  workspace
  build
  introspect
  launch
  domain
  prompt
  aliases
  keybindings
)

local _mod
for _mod in "${_ros2sc_modules[@]}"; do
  local _mod_file="${ROS2SC_LIB_DIR}/${_mod}.zsh"
  if [[ -r "${_mod_file}" ]]; then
    source "${_mod_file}"
  else
    echo "[ros2-supercharged] Warning: missing module '${_mod}.zsh'." >&2
  fi
done
unset _mod _mod_file _ros2sc_modules

# ---------------------------------------------------------------------------
# Register completions.
# ---------------------------------------------------------------------------
if [[ -d "${ROS2SC_COMPLETIONS_DIR}" ]]; then
  fpath=("${ROS2SC_COMPLETIONS_DIR}" $fpath)
  # Only init compinit if the user hasn't already (e.g. oh-my-zsh does it).
  if ! whence compinit >/dev/null 2>&1; then
    autoload -Uz compinit && compinit -i
  fi
fi

# ---------------------------------------------------------------------------
# Wire completions to the commands (defined as functions in the modules).
# ---------------------------------------------------------------------------
if whence compdef >/dev/null 2>&1; then
  compdef _rosws rosws 2>/dev/null
  compdef _cb cb 2>/dev/null
  compdef _cb colcon_clean 2>/dev/null
fi

# ---------------------------------------------------------------------------
# Enable native argcomplete for ros2 / colcon (so Tab completes their args).
# ---------------------------------------------------------------------------
if [[ "${ROS2SC_ENABLE_ARGCOMPLETE}" == "1" ]]; then
  local _ros2sc_argc=""
  if command -v register-python-argcomplete3 >/dev/null 2>&1; then
    _ros2sc_argc="register-python-argcomplete3"
  elif command -v register-python-argcomplete >/dev/null 2>&1; then
    _ros2sc_argc="register-python-argcomplete"
  fi
  if [[ -n "$_ros2sc_argc" ]]; then
    eval "$("$_ros2sc_argc" ros2 2>/dev/null)" 2>/dev/null
    eval "$("$_ros2sc_argc" colcon 2>/dev/null)" 2>/dev/null
  fi
  unset _ros2sc_argc
fi

# ---------------------------------------------------------------------------
# Boot: load persisted state (domain/rmw), then auto-source default workspace
# or fall back to /opt/ros/<ROS2SC_DEFAULT_DISTRO>.
# ---------------------------------------------------------------------------
_ros2sc_restore_domain
_ros2sc_restore_rmw
_ros2sc_activate_default_ws

typeset -g ROS2SC_LOADED=1
