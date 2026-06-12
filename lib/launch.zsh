#!/usr/bin/env zsh
# ============================================================================
#  ros2-supercharged :: launch file picker
#
#  Finds launch files in the active workspace's src tree (falling back to
#  $PWD), resolves the owning package via the nearest package.xml, and
#  prefills an editable `ros2 launch <pkg> <file>` command.
#
#  Adapted from ROS-Hacks' launch_select.
# ============================================================================

# Walk up from a launch file to find its package name (via package.xml).
_ros2sc_pkg_of() {
  local dir="${1:h}" stop="$2"
  while [[ -n "$dir" && "$dir" != "/" && "$dir" != "$stop" ]]; do
    if [[ -f "$dir/package.xml" ]]; then
      command grep -oP '<name>\K[^<]+' "$dir/package.xml" 2>/dev/null | head -n1
      return 0
    fi
    dir="${dir:h}"
  done
  return 1
}

roslaunch_select() {
  emulate -L zsh
  setopt local_options null_glob
  _ros2sc_require ros2 || return 1
  _ros2sc_require fzf || return 1

  # Decide where to search.
  local search_root="${ROS2SC_ACTIVE_WS_PATH:-}/src"
  [[ -d "$search_root" ]] || search_root="$PWD"
  _ros2sc_info "Searching for launch files in ${search_root} ..."

  local -a launch_files
  launch_files=( ${(f)"$(command find "$search_root" \
      \( -path '*/build/*' -o -path '*/install/*' -o -path '*/log/*' -o -path '*/.git/*' \) -prune -o \
      -type f \( -name '*.launch.py' -o -name '*.launch.xml' -o -name '*.launch.yaml' -o -name '*.launch' \) -print 2>/dev/null)"} )

  if (( ${#launch_files} == 0 )); then
    _ros2sc_warn "No launch files found under ${search_root}."
    return 1
  fi

  # Build "pkg/file\tfullpath" rows.
  local -a rows
  local f
  for f in $launch_files; do
    local pkg="$(_ros2sc_pkg_of "$f" "$search_root")"
    [[ -z "$pkg" ]] && pkg="${${f#$search_root/}%%/*}"
    rows+=( "${pkg}/${f:t}"$'\t'"${f}" )
  done

  local selection
  selection=$(printf '%s\n' "${rows[@]}" | _ros2sc_fzf \
    --delimiter='\t' --with-nth=1 \
    --prompt='launch> ' \
    --header='Enter: prefill editable `ros2 launch ...`' \
    --preview='p=$(printf "%s" {} | cut -f2); echo "── $p ──"; (bat --style=plain --color=always "$p" 2>/dev/null || cat "$p") | head -n 200')
  [[ -z "$selection" ]] && return 0

  local display="${selection%%$'\t'*}"
  local pkg="${display%%/*}"
  local file="${display##*/}"
  _ros2sc_prefill "ros2 launch $pkg $file "
}
