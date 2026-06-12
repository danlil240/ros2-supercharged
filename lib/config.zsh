#!/usr/bin/env zsh
# ============================================================================
#  ros2-supercharged :: configuration
#  Central place for every tunable. All values can be overridden by exporting
#  the corresponding variable in your ~/.zshrc *before* the plugin is loaded.
# ============================================================================

# --- Paths ------------------------------------------------------------------
: ${ROS2SC_CONFIG:="${XDG_CONFIG_HOME:-$HOME/.config}/ros2-supercharged"}
typeset -g ROS2SC_CONFIG
typeset -g ROS2SC_WS_FILE="${ROS2SC_CONFIG}/workspaces"
typeset -g ROS2SC_DEFAULT_FILE="${ROS2SC_CONFIG}/default_ws"
typeset -g ROS2SC_DOMAIN_FILE="${ROS2SC_CONFIG}/domain_id"
typeset -g ROS2SC_RMW_FILE="${ROS2SC_CONFIG}/rmw"

# Ensure the config directory exists and the workspaces file is present.
[[ -d "${ROS2SC_CONFIG}" ]] || mkdir -p "${ROS2SC_CONFIG}" 2>/dev/null
[[ -e "${ROS2SC_WS_FILE}" ]] || touch "${ROS2SC_WS_FILE}" 2>/dev/null

# --- ROS distro discovery ---------------------------------------------------
# Auto-detect the newest installed distro if ROS_DISTRO is not already set.
if [[ -z "${ROS2SC_DEFAULT_DISTRO:-}" ]]; then
  if [[ -n "${ROS_DISTRO:-}" ]]; then
    typeset -g ROS2SC_DEFAULT_DISTRO="${ROS_DISTRO}"
  else
    typeset -g ROS2SC_DEFAULT_DISTRO=""
    local _d
    # Prefer the most recent distros first.
    for _d in rolling kilted jazzy iron humble galactic foxy; do
      if [[ -d "/opt/ros/${_d}" ]]; then
        ROS2SC_DEFAULT_DISTRO="${_d}"
        break
      fi
    done
    # Fallback: first directory present under /opt/ros.
    if [[ -z "${ROS2SC_DEFAULT_DISTRO}" && -d /opt/ros ]]; then
      ROS2SC_DEFAULT_DISTRO="${$(command ls -1 /opt/ros 2>/dev/null | head -n1)}"
    fi
    unset _d
  fi
fi

# Known distros (used for validation + completion).
typeset -ga ROS2SC_KNOWN_DISTROS=(
  ardent bouncy crystal dashing eloquent
  foxy galactic humble iron jazzy kilted rolling
)

# Suggested RMW implementations (used for fzf + completion).
typeset -ga ROS2SC_RMW_VENDORS=(
  rmw_fastrtps_cpp
  rmw_cyclonedds_cpp
  rmw_zenoh_cpp
  rmw_connextdds
)

# --- Build defaults ---------------------------------------------------------
# Extra args always passed to `colcon build` via cb. Override freely.
: ${CB_EXTRA_ARGS:="--symlink-install"}
export CB_EXTRA_ARGS

# --- fzf defaults -----------------------------------------------------------
# Shared options applied to every fzf picker in this plugin.
: ${ROS2SC_FZF_HEIGHT:="60%"}
: ${ROS2SC_FZF_PREVIEW_WINDOW:="right:55%:wrap"}
typeset -g ROS2SC_FZF_HEIGHT ROS2SC_FZF_PREVIEW_WINDOW

# --- Feature toggles --------------------------------------------------------
# Set to 0 to disable.
: ${ROS2SC_ENABLE_ALIASES:=1}
# Keybindings are opt-in to avoid clobbering the user's existing bindings.
: ${ROS2SC_ENABLE_KEYBINDINGS:=0}
# Automatically source argcomplete for ros2/colcon.
: ${ROS2SC_ENABLE_ARGCOMPLETE:=1}
# On shell startup: activate default workspace, or source /opt/ros/<distro>.
: ${ROS2SC_AUTO_SOURCE:=1}
typeset -g ROS2SC_ENABLE_ALIASES ROS2SC_ENABLE_KEYBINDINGS ROS2SC_ENABLE_ARGCOMPLETE ROS2SC_AUTO_SOURCE

# ---------------------------------------------------------------------------
# Small shared helpers.
# ---------------------------------------------------------------------------

# Check that a command exists; print a friendly hint otherwise.
_ros2sc_require() {
  local cmd="$1" hint="${2:-}"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    _ros2sc_err "'$cmd' is not installed.${hint:+ $hint}"
    return 1
  fi
  return 0
}

# Push a command onto the shell history, echo it, then run it.
# This mirrors the oh-my-zsh-ros2-plugin behaviour so the command is reusable.
_ros2sc_run() {
  local cmd="$*"
  [[ -z "$cmd" ]] && return 1
  print -s -- "$cmd"
  _ros2sc_info "Running: ${cmd}"
  eval -- "$cmd"
}

# Build the shared fzf invocation. Pass extra fzf args after a literal "--".
# Usage: some_list | _ros2sc_fzf --prompt="x> " --preview '...'
_ros2sc_fzf() {
  command fzf \
    --height="${ROS2SC_FZF_HEIGHT}" \
    --border \
    --ansi \
    --preview-window="${ROS2SC_FZF_PREVIEW_WINDOW}" \
    "$@"
}
