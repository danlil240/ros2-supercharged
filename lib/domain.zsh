#!/usr/bin/env zsh
# ============================================================================
#  ros2-supercharged :: domain id, RMW, environment helpers
# ============================================================================

# Set + persist ROS_DOMAIN_ID (0-250). With no arg, prints the current value.
rosdomain() {
  emulate -L zsh
  local id="$1"
  if [[ -z "$id" ]]; then
    _ros2sc_info "ROS_DOMAIN_ID = ${ROS_DOMAIN_ID:-<unset>}"
    return 0
  fi
  if [[ "$id" == "unset" ]]; then
    : >| "${ROS2SC_DOMAIN_FILE}"
    unset ROS_DOMAIN_ID
    _ros2sc_ok "ROS_DOMAIN_ID cleared."
    return 0
  fi
  if [[ "$id" =~ '^([0-9]|[1-9][0-9]|1[0-9]{2}|2[0-4][0-9]|250)$' ]]; then
    export ROS_DOMAIN_ID="$id"
    print -r -- "$id" >| "${ROS2SC_DOMAIN_FILE}"
    _ros2sc_ok "ROS_DOMAIN_ID = ${id} (persisted)."
  else
    _ros2sc_err "ROS_DOMAIN_ID must be an integer between 0 and 250."
    return 1
  fi
}

# Set + persist RMW_IMPLEMENTATION. With no arg, fzf-pick from suggestions.
rosrmw() {
  emulate -L zsh
  local impl="$1"
  if [[ -z "$impl" ]]; then
    if command -v fzf >/dev/null 2>&1; then
      impl=$(printf '%s\n' "${ROS2SC_RMW_VENDORS[@]}" | _ros2sc_fzf \
        --prompt='rmw> ' --header="Current: ${RMW_IMPLEMENTATION:-<default>}" \
        --preview='echo {}')
    else
      _ros2sc_info "RMW_IMPLEMENTATION = ${RMW_IMPLEMENTATION:-<default>}"
      return 0
    fi
  fi
  [[ -z "$impl" ]] && return 0
  if [[ "$impl" == "unset" ]]; then
    : >| "${ROS2SC_RMW_FILE}"
    unset RMW_IMPLEMENTATION
    _ros2sc_ok "RMW_IMPLEMENTATION cleared."
    return 0
  fi
  export RMW_IMPLEMENTATION="$impl"
  print -r -- "$impl" >| "${ROS2SC_RMW_FILE}"
  _ros2sc_ok "RMW_IMPLEMENTATION = ${impl} (persisted)."
}

# Pretty-print the relevant ROS 2 environment.
rosenv() {
  emulate -L zsh
  local var
  _ros2sc_info "ROS 2 environment:"
  for var in ROS_DISTRO ROS_VERSION ROS_DOMAIN_ID RMW_IMPLEMENTATION \
             ROS_LOCALHOST_ONLY ROS_AUTOMATIC_DISCOVERY_RANGE \
             ROSWS_ACTIVE_WS ROS2SC_ACTIVE_WS ROS2SC_ACTIVE_WS_PATH; do
    if [[ -n "${(P)var}" ]]; then
      printf "  ${ROS2SC_C_CYAN}%-28s${ROS2SC_C_RESET} %s\n" "$var" "${(P)var}"
    fi
  done
  print -r -- "  ${ROS2SC_C_DIM}(prefixes)${ROS2SC_C_RESET}"
  printenv 2>/dev/null | command grep -E '^(AMENT_PREFIX_PATH|CMAKE_PREFIX_PATH|COLCON_PREFIX_PATH)=' \
    | sed 's/^/    /'
}

# Toggle ROS_LOCALHOST_ONLY for quick network isolation.
roslocal() {
  if [[ "${ROS_LOCALHOST_ONLY:-0}" == "1" ]]; then
    unset ROS_LOCALHOST_ONLY
    _ros2sc_ok "ROS_LOCALHOST_ONLY off (network discovery enabled)."
  else
    export ROS_LOCALHOST_ONLY=1
    _ros2sc_ok "ROS_LOCALHOST_ONLY on (localhost only)."
  fi
}

# Kill running ROS 2 / Gazebo processes (best effort).
roskill() {
  emulate -L zsh
  _ros2sc_warn "Terminating ROS 2 and Gazebo processes..."
  command pkill -f 'ros2' 2>/dev/null
  command pkill -f 'ros-args' 2>/dev/null
  command pkill -f '_ros2_daemon' 2>/dev/null
  command pkill -f 'gz sim' 2>/dev/null
  command pkill -f 'gzserver' 2>/dev/null
  command pkill -f 'gzclient' 2>/dev/null
  command pkill -f 'rviz2' 2>/dev/null
  _ros2sc_ok "Done."
}
