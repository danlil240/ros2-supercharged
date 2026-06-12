#!/usr/bin/env zsh
# ============================================================================
#  ros2-supercharged :: curated aliases  (disable with ROS2SC_ENABLE_ALIASES=0)
# ============================================================================

if [[ "${ROS2SC_ENABLE_ALIASES}" != "1" ]]; then
  return 0
fi

# --- ros2 verb shortcuts ----------------------------------------------------
alias rt='ros2 topic'
alias rtl='ros2 topic list'
alias rte='ros2 topic echo'
alias rthz='ros2 topic hz'
alias rtbw='ros2 topic bw'
alias rn='ros2 node'
alias rnl='ros2 node list'
alias rs='ros2 service'
alias rsl='ros2 service list'
alias rp='ros2 param'
alias rpl='ros2 param list'
alias ra='ros2 action'
alias ral='ros2 action list'
alias rb='ros2 bag'
alias rl='ros2 launch'
alias rr='ros2 run'
alias rif='ros2 interface'

# --- workspace / build ------------------------------------------------------
alias rw='rosws'                 # quick access to workspace manager
alias rws='rosws'                # fzf selector when called with no args
alias cw='rosws cd'              # cd to active (or named) workspace root
alias cs='rosws cd "" src'       # cd to active workspace src/
alias cg='touch COLCON_IGNORE'   # ignore current package
alias rcg='rm -f COLCON_IGNORE'  # un-ignore current package

# --- environment ------------------------------------------------------------
alias pR='rosenv'
alias rosclean='find ~/.ros/log/* -mtime +5 -exec rm -r {} \; 2>/dev/null'

# Source the detected/active distro into the current shell.
sr() {
  if _ros2sc_source_default_distro; then
    _ros2sc_ok "Sourced /opt/ros/${ROS_DISTRO:-$ROS2SC_DEFAULT_DISTRO}."
  else
    _ros2sc_err "No ROS distro found to source (set ROS2SC_DEFAULT_DISTRO)."
    return 1
  fi
}

# Friendly aliases for the longer introspection commands.
alias rbag='rosbag_play'
alias rbaginfo='rosbag_info'
alias rls='roslaunch_select'
