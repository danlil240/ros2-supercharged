#!/usr/bin/env zsh
# ============================================================================
#  ros2-supercharged :: build tooling
#
#  - cb            build the active (or a named) workspace from anywhere
#  - cbd / cbr     build in Debug / Release
#  - cbp           fzf-pick packages then --packages-select build
#  - cbut          fzf-pick a package then --packages-up-to build
#  - colcon_clean  wipe build/install/log of the active (or named) workspace
#  - cbe           fzf colcon error/warning browser
#
#  cb's build-from-anywhere + colcon argcomplete passthrough is adapted from
#  Butakus/ros2-env; the error browser is adapted from ROS-Hacks.
# ============================================================================

# Resolve the target workspace path for build commands.
# Sets ws_path (expanded). Returns 1 if none could be determined.
_ros2sc_resolve_build_ws() {
  local ws_name="$1"
  ws_path=""
  local ws_distro; local -a ws_parents
  _ros2sc_load_workspaces
  if [[ -n "$ws_name" ]]; then
    if _ros2sc_parse_ws "$ws_name"; then return 0; fi
    _ros2sc_err "Workspace '${ws_name}' is not registered."
    return 1
  fi
  # No name: prefer the active workspace, else walk up from $PWD.
  local active="$(ros2sc_active_ws)"
  if [[ -n "$active" ]] && _ros2sc_parse_ws "$active"; then
    return 0
  fi
  local d="$PWD"
  while [[ "$d" != "/" ]]; do
    if [[ -d "$d/src" || -f "$d/.colcon_ws" ]]; then ws_path="$d"; return 0; fi
    d="${d:h}"
  done
  _ros2sc_err "No active workspace and \$PWD is not inside one. Use 'rosws <ws>' first."
  return 1
}

# Core build: source env, then colcon build inside the workspace.
_ros2sc_do_build() {
  local ws_path="$1"; shift
  _ros2sc_require colcon "Install python3-colcon-common-extensions." || return 1
  local -a extra=( ${=CB_EXTRA_ARGS} )
  _ros2sc_info "colcon build ${extra[*]} $* ${ROS2SC_C_DIM}(in ${ws_path})${ROS2SC_C_RESET}"
  ( cd "$ws_path" && command colcon build "${extra[@]}" "$@" )
}

cb() {
  emulate -L zsh
  local ws_name=""
  local -a colcon_args=()

  if [[ -n "$1" && "$1" != -* ]]; then
    # First token might be a workspace name.
    _ros2sc_load_workspaces
    if [[ -n "${ros2sc_workspaces[$1]}" ]]; then
      ws_name="$1"; shift
    fi
  fi
  colcon_args=( "$@" )

  local ws_path
  _ros2sc_resolve_build_ws "$ws_name" || return 1

  # Source env (so the right distro/overlays are active) when we have a name.
  [[ -n "$ws_name" ]] && _ros2sc_source_ws_env "$ws_name" >/dev/null

  _ros2sc_do_build "$ws_path" "${colcon_args[@]}"
  local ret=$?

  # Re-source so freshly built packages are available immediately.
  if [[ -f "$ws_path/install/local_setup.zsh" ]]; then
    source "$ws_path/install/local_setup.zsh"
    _ros2sc_restore_domain; _ros2sc_restore_rmw
  fi

  if (( ret == 0 )); then
    _ros2sc_ok "Build finished."
  else
    _ros2sc_err "Build failed. Run 'cbe' to browse the errors."
  fi
  return $ret
}

cbd() { cb "$@" --cmake-args -DCMAKE_BUILD_TYPE=Debug; }
cbr() { cb "$@" --cmake-args -DCMAKE_BUILD_TYPE=Release; }

# fzf-pick one or more packages, then build just those.
cbp() {
  emulate -L zsh
  _ros2sc_require fzf || return 1
  local ws_path; _ros2sc_resolve_build_ws "" || return 1
  local -a pkgs
  pkgs=( ${(f)"$(command colcon --log-base /dev/null list --base-paths "$ws_path/src" 2>/dev/null | awk '{print $1}')"} )
  if (( ${#pkgs} == 0 )); then
    _ros2sc_warn "No packages found under ${ws_path}/src."
    return 1
  fi
  local selected
  selected=$(printf '%s\n' "${pkgs[@]}" | _ros2sc_fzf --multi \
    --prompt='packages-select> ' \
    --header='Tab: multi-select   Enter: build selected' \
    --preview="command colcon --log-base /dev/null list --base-paths '$ws_path/src' --packages-select {} 2>/dev/null")
  [[ -z "$selected" ]] && return 0
  cb --packages-select ${(f)selected}
}

# fzf-pick one package, then build it and everything it depends on.
cbut() {
  emulate -L zsh
  _ros2sc_require fzf || return 1
  local ws_path; _ros2sc_resolve_build_ws "" || return 1
  local -a pkgs
  pkgs=( ${(f)"$(command colcon --log-base /dev/null list --base-paths "$ws_path/src" 2>/dev/null | awk '{print $1}')"} )
  (( ${#pkgs} == 0 )) && { _ros2sc_warn "No packages found."; return 1; }
  local pkg
  pkg=$(printf '%s\n' "${pkgs[@]}" | _ros2sc_fzf --prompt='packages-up-to> ')
  [[ -z "$pkg" ]] && return 0
  cb --packages-up-to "$pkg"
}

# colcon_clean: remove build/install/log for the active or named workspace.
colcon_clean() {
  emulate -L zsh
  local ws_path; _ros2sc_resolve_build_ws "$1" || return 1
  local d
  _ros2sc_info "Cleaning build artifacts in ${ws_path}"
  for d in build install log; do
    [[ -d "$ws_path/$d" ]] && command rm -rf "$ws_path/$d"
  done
  _ros2sc_ok "Cleaned (build/install/log removed)."
}

# ---------------------------------------------------------------------------
# cbe: interactive colcon error / warning browser.
# ---------------------------------------------------------------------------
_ros2sc_log_dir() {
  local ws_path; _ros2sc_resolve_build_ws "" 2>/dev/null || return 1
  if [[ -d "$ws_path/log/latest_build" ]]; then
    print -r -- "$ws_path/log/latest_build"
  elif [[ -d "$ws_path/log" ]]; then
    print -r -- "$ws_path/log"
  else
    return 1
  fi
}

cbe() {
  emulate -L zsh
  local log_root; log_root="$(_ros2sc_log_dir)" || { _ros2sc_err "No colcon log dir. Build first (cb)."; return 1; }
  _ros2sc_require fzf || return 1

  # One row per package: "E:n  W:n  pkg  logfile"
  local -a rows
  local d log errs warns ce cw
  for d in "$log_root"/*(/N); do
    log="$d/stdout_stderr.log"
    [[ -f "$log" ]] || continue
    errs=$(command grep -ciE 'error:|error ' "$log" 2>/dev/null); errs=${errs//[^0-9]/}
    warns=$(command grep -ciE 'warning:' "$log" 2>/dev/null); warns=${warns//[^0-9]/}
    ce="${ROS2SC_C_RED}" cw="${ROS2SC_C_YELLOW}"
    (( ${errs:-0} == 0 )) && ce="${ROS2SC_C_DIM}"
    (( ${warns:-0} == 0 )) && cw="${ROS2SC_C_DIM}"
    rows+=( "${ce}E:${errs:-0}${ROS2SC_C_RESET}  ${cw}W:${warns:-0}${ROS2SC_C_RESET}  ${d:t}"$'\t'"$log" )
  done
  if (( ${#rows} == 0 )); then
    _ros2sc_warn "No package logs found in ${log_root}."
    return 0
  fi

  local preview='log=$(printf "%s" {} | cut -f2);
    grep -nE --color=always "error:|error |warning:" "$log" | head -n 200 || tail -n 120 "$log"'

  local selection
  selection=$(printf '%s\n' "${rows[@]}" | _ros2sc_fzf \
    --delimiter='\t' --with-nth=1 \
    --prompt='colcon log> ' \
    --header='Enter: open full log in pager' \
    --preview="$preview")
  [[ -z "$selection" ]] && return 0
  local log="${selection##*$'\t'}"
  ${PAGER:-less} +G "$log"
}
alias show_colcon_errors='cbe'
