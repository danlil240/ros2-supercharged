#!/usr/bin/env zsh
# ============================================================================
#  ros2-supercharged :: keybindings  (opt-in: ROS2SC_ENABLE_KEYBINDINGS=1)
#
#  These are off by default so they never clobber your existing bindings.
#  Enable by adding `export ROS2SC_ENABLE_KEYBINDINGS=1` before loading.
#
#  Defaults (Alt = Meta/Esc):
#    Alt-w   open the workspace selector (rosws)
#    Alt-l   launch file picker
#    Alt-e   topic echo picker
#    Alt-i   node info picker
#    Alt-b   build active workspace (cb)
# ============================================================================

if [[ "${ROS2SC_ENABLE_KEYBINDINGS}" != "1" ]]; then
  return 0
fi
# Only in interactive shells.
[[ $- == *i* ]] || return 0

# Replace the current buffer with a command and run it.
_ros2sc_kb_run() { BUFFER="$1"; zle accept-line; }

_ros2sc_kb_ws()     { _ros2sc_kb_run "rosws"; }
_ros2sc_kb_launch() { _ros2sc_kb_run "roslaunch_select"; }
_ros2sc_kb_echo()   { _ros2sc_kb_run "rtecho"; }
_ros2sc_kb_node()   { _ros2sc_kb_run "rninfo"; }
_ros2sc_kb_build()  { _ros2sc_kb_run "cb"; }

zle -N _ros2sc_kb_ws
zle -N _ros2sc_kb_launch
zle -N _ros2sc_kb_echo
zle -N _ros2sc_kb_node
zle -N _ros2sc_kb_build

# Bind in both emacs and viins so it works regardless of keymap.
local map
for map in emacs viins; do
  bindkey -M "$map" '^[w' _ros2sc_kb_ws
  bindkey -M "$map" '^[l' _ros2sc_kb_launch
  bindkey -M "$map" '^[e' _ros2sc_kb_echo
  bindkey -M "$map" '^[i' _ros2sc_kb_node
  bindkey -M "$map" '^[b' _ros2sc_kb_build
done
unset map
