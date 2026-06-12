#!/usr/bin/env zsh
# ============================================================================
#  ros2-supercharged :: colored output helpers
# ============================================================================

typeset -g ROS2SC_C_RESET=$'\033[0m'
typeset -g ROS2SC_C_RED=$'\033[91m'
typeset -g ROS2SC_C_GREEN=$'\033[92m'
typeset -g ROS2SC_C_YELLOW=$'\033[93m'
typeset -g ROS2SC_C_BLUE=$'\033[94m'
typeset -g ROS2SC_C_CYAN=$'\033[96m'
typeset -g ROS2SC_C_BOLD=$'\033[1m'
typeset -g ROS2SC_C_DIM=$'\033[2m'

# Respect NO_COLOR (https://no-color.org) and non-tty output.
if [[ -n "${NO_COLOR:-}" ]]; then
  ROS2SC_C_RESET="" ROS2SC_C_RED="" ROS2SC_C_GREEN="" ROS2SC_C_YELLOW=""
  ROS2SC_C_BLUE="" ROS2SC_C_CYAN="" ROS2SC_C_BOLD="" ROS2SC_C_DIM=""
fi

_ros2sc_info()  { print -r -- "${ROS2SC_C_CYAN}::${ROS2SC_C_RESET} $*"; }
_ros2sc_ok()    { print -r -- "${ROS2SC_C_GREEN}✓${ROS2SC_C_RESET} $*"; }
_ros2sc_warn()  { print -r -- "${ROS2SC_C_YELLOW}!${ROS2SC_C_RESET} $*" >&2; }
_ros2sc_err()   { print -r -- "${ROS2SC_C_RED}✗${ROS2SC_C_RESET} $*" >&2; }
