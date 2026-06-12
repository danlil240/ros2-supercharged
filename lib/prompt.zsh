#!/usr/bin/env zsh
# ============================================================================
#  ros2-supercharged :: prompt integration
#
#  - ros2sc_prompt_info   : drop into any PROMPT/RPROMPT
#  - prompt_ros2_workspace: Powerlevel10k segment (add 'ros2_workspace' to
#                           your POWERLEVEL9K_*_PROMPT_ELEMENTS)
# ============================================================================

# Plain prompt snippet, e.g.  RPROMPT='$(ros2sc_prompt_info)'
# Renders "  ros:<ws>@<domain>" only when a workspace is active.
ros2sc_prompt_info() {
  local ws="$(ros2sc_active_ws)"
  [[ -z "$ws" ]] && return 0
  local dom="${ROS_DOMAIN_ID:-}"
  if [[ -n "$dom" && "$dom" != "0" ]]; then
    print -rn -- "%F{green}\uf1b3 ${ws}:${dom}%f"
  else
    print -rn -- "%F{green}\uf1b3 ${ws}%f"
  fi
}

# Powerlevel10k custom segment.
prompt_ros2_workspace() {
  local ws="$(ros2sc_active_ws)"
  [[ -z "$ws" ]] && return
  local dom="${ROS_DOMAIN_ID:-}"
  local text="$ws"
  [[ -n "$dom" && "$dom" != "0" ]] && text="${ws}:${dom}"
  p10k segment -i '\uf1b3' -f "${POWERLEVEL9K_ROS2_WORKSPACE_FOREGROUND:-green}" -t "$text"
}

# Tell p10k how to render the segment by default (icon + color), without
# clobbering user overrides.
typeset -g POWERLEVEL9K_ROS2_WORKSPACE_FOREGROUND="${POWERLEVEL9K_ROS2_WORKSPACE_FOREGROUND:-2}"
