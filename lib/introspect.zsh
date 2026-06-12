#!/usr/bin/env zsh
# ============================================================================
#  ros2-supercharged :: fzf introspection
#
#  Every interactive command opens an fzf picker with a live preview, then
#  either runs the chosen command (and pushes it to history) or prefills it
#  on the command line for editing.
#
#  Core fzf+preview idea from farzadsw/oh-my-zsh-ros2-plugin, expanded to
#  cover services, params, actions, interfaces, bags, lifecycle and run.
# ============================================================================

# Generic picker: reads candidate lines on stdin.
#   $1 = prompt   $2 = preview command (may use {} / {1} ...)
_ros2sc_pick() {
  local prompt="$1" preview="$2"
  if [[ -n "$preview" ]]; then
    _ros2sc_fzf --prompt="$prompt" --preview="$preview"
  else
    _ros2sc_fzf --prompt="$prompt"
  fi
}

# Guard used by every command below.
_ros2sc_introspect_ready() {
  _ros2sc_require ros2 "Source a ROS 2 environment first (rosws <ws>)." || return 1
  _ros2sc_require fzf "Install it from https://github.com/junegunn/fzf" || return 1
  return 0
}

# Prefill an editable command on the next prompt (zsh buffer stack).
_ros2sc_prefill() { print -z -- "$*"; }

# ===========================================================================
#  Topics
# ===========================================================================
_ros2sc_pick_topic() {
  ros2 topic list 2>/dev/null | _ros2sc_pick "${1:-topic> }" 'ros2 topic info -v {} 2>/dev/null'
}

rtecho()  { _ros2sc_introspect_ready || return 1; local t=$(_ros2sc_pick_topic "echo topic> ");  [[ -n $t ]] && _ros2sc_run "ros2 topic echo $t"; }
rthz()    { _ros2sc_introspect_ready || return 1; local t=$(_ros2sc_pick_topic "hz topic> ");    [[ -n $t ]] && _ros2sc_run "ros2 topic hz $t"; }
rtbw()    { _ros2sc_introspect_ready || return 1; local t=$(_ros2sc_pick_topic "bw topic> ");    [[ -n $t ]] && _ros2sc_run "ros2 topic bw $t"; }
rtdelay() { _ros2sc_introspect_ready || return 1; local t=$(_ros2sc_pick_topic "delay topic> "); [[ -n $t ]] && _ros2sc_run "ros2 topic delay $t"; }
rtinfo()  { _ros2sc_introspect_ready || return 1; local t=$(_ros2sc_pick_topic "info topic> ");  [[ -n $t ]] && _ros2sc_run "ros2 topic info -v $t"; }
rttype()  { _ros2sc_introspect_ready || return 1; local t=$(_ros2sc_pick_topic "type topic> ");  [[ -n $t ]] && _ros2sc_run "ros2 topic type $t"; }

# Select a topic, resolve its type, prefill an editable `ros2 topic pub`.
rtpub() {
  _ros2sc_introspect_ready || return 1
  local t=$(_ros2sc_pick_topic "pub topic> "); [[ -z $t ]] && return 0
  local ty=$(ros2 topic type "$t" 2>/dev/null | head -n1)
  _ros2sc_prefill "ros2 topic pub --once $t ${ty} \"{}\""
}

# Show the message definition behind a topic.
rtmsg() {
  _ros2sc_introspect_ready || return 1
  local t=$(_ros2sc_pick_topic "msg topic> "); [[ -z $t ]] && return 0
  local ty=$(ros2 topic type "$t" 2>/dev/null | head -n1)
  [[ -n $ty ]] && _ros2sc_run "ros2 interface show $ty"
}

# ===========================================================================
#  Nodes
# ===========================================================================
_ros2sc_pick_node() {
  ros2 node list 2>/dev/null | _ros2sc_pick "${1:-node> }" 'ros2 node info {} 2>/dev/null'
}

rninfo() { _ros2sc_introspect_ready || return 1; local n=$(_ros2sc_pick_node "info node> "); [[ -n $n ]] && _ros2sc_run "ros2 node info $n"; }

# ===========================================================================
#  Services
# ===========================================================================
_ros2sc_pick_service() {
  ros2 service list 2>/dev/null | _ros2sc_pick "${1:-service> }" 'echo "Type:"; ros2 service type {} 2>/dev/null'
}

rsinfo() { _ros2sc_introspect_ready || return 1; local s=$(_ros2sc_pick_service "type service> "); [[ -n $s ]] && _ros2sc_run "ros2 service type $s"; }

rscall() {
  _ros2sc_introspect_ready || return 1
  local s=$(_ros2sc_pick_service "call service> "); [[ -z $s ]] && return 0
  local ty=$(ros2 service type "$s" 2>/dev/null | head -n1)
  _ros2sc_prefill "ros2 service call $s ${ty} \"{}\""
}

# ===========================================================================
#  Parameters
# ===========================================================================
_ros2sc_pick_param() {
  # $1 = node ; prints "node param"
  local node="$1"
  ros2 param list "$node" 2>/dev/null | sed 's/^[[:space:]]*//' \
    | _ros2sc_pick "param> " "ros2 param describe $node {} 2>/dev/null"
}

rpget() {
  _ros2sc_introspect_ready || return 1
  local n=$(_ros2sc_pick_node "param node> "); [[ -z $n ]] && return 0
  local p=$(_ros2sc_pick_param "$n"); [[ -z $p ]] && return 0
  _ros2sc_run "ros2 param get $n $p"
}

rpset() {
  _ros2sc_introspect_ready || return 1
  local n=$(_ros2sc_pick_node "param node> "); [[ -z $n ]] && return 0
  local p=$(_ros2sc_pick_param "$n"); [[ -z $p ]] && return 0
  _ros2sc_prefill "ros2 param set $n $p "
}

rplist() {
  _ros2sc_introspect_ready || return 1
  local n=$(_ros2sc_pick_node "param node> "); [[ -n $n ]] && _ros2sc_run "ros2 param list $n"
}

# ===========================================================================
#  Actions
# ===========================================================================
_ros2sc_pick_action() {
  ros2 action list 2>/dev/null | _ros2sc_pick "${1:-action> }" 'ros2 action info {} 2>/dev/null'
}

rainfo() { _ros2sc_introspect_ready || return 1; local a=$(_ros2sc_pick_action "info action> "); [[ -n $a ]] && _ros2sc_run "ros2 action info $a"; }

rasend() {
  _ros2sc_introspect_ready || return 1
  local a=$(_ros2sc_pick_action "send action> "); [[ -z $a ]] && return 0
  local ty=$(ros2 action info "$a" 2>/dev/null | sed -n 's/^Action type: //p' | head -n1)
  _ros2sc_prefill "ros2 action send_goal $a ${ty} \"{}\""
}

# ===========================================================================
#  Interfaces (msg / srv / action definitions)
# ===========================================================================
rifshow() {
  _ros2sc_introspect_ready || return 1
  local i=$(ros2 interface list 2>/dev/null | sed 's/^[[:space:]]*//' | command grep -v ':$' \
    | _ros2sc_pick "interface> " 'ros2 interface show {} 2>/dev/null')
  [[ -n $i ]] && _ros2sc_run "ros2 interface show $i"
}

# ===========================================================================
#  Run an executable (pkg + executable picker)
# ===========================================================================
rrun() {
  _ros2sc_introspect_ready || return 1
  local sel=$(ros2 pkg executables 2>/dev/null \
    | _ros2sc_pick "run> " 'ros2 pkg prefix {1} 2>/dev/null')
  [[ -z $sel ]] && return 0
  local pkg="${sel%% *}" exe="${sel##* }"
  _ros2sc_prefill "ros2 run $pkg $exe "
}

# ===========================================================================
#  Lifecycle
# ===========================================================================
roslifecycle() {
  _ros2sc_introspect_ready || return 1
  local n=$(ros2 lifecycle nodes 2>/dev/null | _ros2sc_pick "lifecycle node> " 'ros2 lifecycle get {} 2>/dev/null')
  [[ -z $n ]] && return 0
  local t=$(ros2 lifecycle list "$n" 2>/dev/null | sed 's/^[[:space:]-]*//; s/ .*//' \
    | command grep -v '^$' | _ros2sc_pick "transition> ")
  [[ -n $t ]] && _ros2sc_run "ros2 lifecycle set $n $t"
}

# ===========================================================================
#  Bags
# ===========================================================================
_ros2sc_pick_bag() {
  # Discover bag directories (those containing metadata.yaml) under $PWD.
  local -a bags
  bags=( ${(f)"$(command find "${1:-$PWD}" -maxdepth 4 -name metadata.yaml 2>/dev/null | sed 's#/metadata.yaml##' | sort -u)"} )
  (( ${#bags} == 0 )) && { _ros2sc_warn "No ROS 2 bags (metadata.yaml) found under ${1:-$PWD}."; return 1; }
  printf '%s\n' "${bags[@]}" | _ros2sc_pick "bag> " 'ros2 bag info {} 2>/dev/null'
}

rosbag_play() {
  _ros2sc_introspect_ready || return 1
  local b=$(_ros2sc_pick_bag "$1"); [[ -n $b ]] && _ros2sc_prefill "ros2 bag play $b "
}
rosbag_info() {
  _ros2sc_introspect_ready || return 1
  local b=$(_ros2sc_pick_bag "$1"); [[ -n $b ]] && _ros2sc_run "ros2 bag info $b"
}
