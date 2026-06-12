#!/usr/bin/env zsh
# ============================================================================
#  ros2-supercharged :: workspace management (rosws)
#
#  A named ROS 2 workspace registry with per-workspace distro + overlay
#  chaining (inspired by Butakus/ros2-env, which itself adapted mfaerevaag/wd),
#  combined with an fzf interactive selector (inspired by ROS-Hacks).
#
#  Storage format, one workspace per line in $ROS2SC_WS_FILE:
#      name:distro[:parent_path...]:path
# ============================================================================

# Global registry: ros2sc_workspaces[name] = "distro[:parent...]:path"
typeset -gA ros2sc_workspaces

# ---------------------------------------------------------------------------
# Load the registry from disk into ros2sc_workspaces.
# ---------------------------------------------------------------------------
_ros2sc_load_workspaces() {
  ros2sc_workspaces=()
  [[ -e "${ROS2SC_WS_FILE}" ]] || return 0
  local line arr
  local -a workspaces_list=( ${(f)"$(<"${ROS2SC_WS_FILE}")"} )
  for line in $workspaces_list; do
    [[ -z "$line" ]] && continue
    arr=( ${(s,:,)line} )
    local ws_name="${arr[1]}"
    # Everything after the name: distro[:parents...]:path
    ros2sc_workspaces[$ws_name]="${(j,:,)arr[2,-1]}"
  done
}

# ---------------------------------------------------------------------------
# Parse a workspace entry. Sets (in caller scope): ws_distro, ws_path, ws_parents
# Returns 1 if the workspace is unknown.
# ---------------------------------------------------------------------------
_ros2sc_parse_ws() {
  local ws_name="$1"
  [[ -n "${ros2sc_workspaces[$ws_name]}" ]] || return 1
  local -a data=( ${(s,:,)ros2sc_workspaces[$ws_name]} )
  ws_distro="${data[1]}"
  ws_path="${data[-1]/#\~/$HOME}"
  ws_parents=( ${data[2,-2]} )
  return 0
}

# ---------------------------------------------------------------------------
# Re-export persisted ROS_DOMAIN_ID / RMW_IMPLEMENTATION.
# ---------------------------------------------------------------------------
_ros2sc_restore_domain() {
  if [[ -s "${ROS2SC_DOMAIN_FILE}" ]]; then
    export ROS_DOMAIN_ID="$(<"${ROS2SC_DOMAIN_FILE}")"
  fi
}
_ros2sc_restore_rmw() {
  if [[ -s "${ROS2SC_RMW_FILE}" ]]; then
    export RMW_IMPLEMENTATION="$(<"${ROS2SC_RMW_FILE}")"
  fi
}

# ---------------------------------------------------------------------------
# Source a workspace environment: base distro -> overlays -> workspace.
# ---------------------------------------------------------------------------
_ros2sc_source_ws_env() {
  local ws_name="$1"
  local ws_distro ws_path; local -a ws_parents
  if ! _ros2sc_parse_ws "$ws_name"; then
    _ros2sc_err "Unknown workspace '${ws_name}'."
    return 1
  fi

  # Base distro (full setup resets the underlay before re-layering).
  if [[ -n "$ws_distro" && -f "/opt/ros/${ws_distro}/setup.zsh" ]]; then
    source "/opt/ros/${ws_distro}/setup.zsh"
  elif [[ -n "$ws_distro" ]]; then
    _ros2sc_warn "Distro '${ws_distro}' not found under /opt/ros (continuing)."
  fi

  # Overlay parent workspaces in order.
  local parent
  for parent in $ws_parents; do
    local p="${parent/#\~/$HOME}/install/local_setup.zsh"
    [[ -f "$p" ]] && source "$p" || _ros2sc_warn "Parent overlay not built: ${parent}"
  done

  # Finally the workspace itself (skip gracefully if not built yet).
  if [[ -f "${ws_path}/install/local_setup.zsh" ]]; then
    source "${ws_path}/install/local_setup.zsh"
  else
    _ros2sc_warn "Workspace '${ws_name}' is not built yet (no install/). Sourced distro only."
  fi

  export ROSWS_ACTIVE_WS="$ws_name"
  export ROS2SC_ACTIVE_WS="$ws_name"
  export ROS2SC_ACTIVE_WS_PATH="$ws_path"

  # Re-apply persisted domain / rmw (sourcing setup files can reset them).
  _ros2sc_restore_domain
  _ros2sc_restore_rmw
  return 0
}

# Activate (source + announce) a workspace.
_ros2sc_activate_ws() {
  local ws_name="$1"
  _ros2sc_source_ws_env "$ws_name" || return 1
  local ws_distro ws_path; local -a ws_parents
  _ros2sc_parse_ws "$ws_name"
  _ros2sc_ok "Activated ${ROS2SC_C_BOLD}${ws_name}${ROS2SC_C_RESET} ${ROS2SC_C_DIM}[${ws_distro}]${ROS2SC_C_RESET} -> ${ws_path}"
}

# Source the detected/default ROS 2 distro from /opt/ros.
_ros2sc_source_default_distro() {
  local distro="${1:-${ROS2SC_DEFAULT_DISTRO:-${ROS_DISTRO:-}}}"
  [[ -z "$distro" ]] && return 1
  if [[ -f "/opt/ros/${distro}/setup.zsh" ]]; then
    source "/opt/ros/${distro}/setup.zsh"
    _ros2sc_restore_domain
    _ros2sc_restore_rmw
    return 0
  fi
  return 1
}

# Activate the configured default workspace, if any.
# Otherwise source /opt/ros/<ROS2SC_DEFAULT_DISTRO> so every new shell has ROS 2.
_ros2sc_activate_default_ws() {
  [[ "${ROS2SC_AUTO_SOURCE}" == "1" ]] || return 0

  local default_ws=""
  if [[ -s "${ROS2SC_DEFAULT_FILE}" ]]; then
    default_ws="$(<"${ROS2SC_DEFAULT_FILE}")"
  fi

  if [[ -n "$default_ws" ]]; then
    _ros2sc_load_workspaces
    if [[ -n "${ros2sc_workspaces[$default_ws]}" ]]; then
      _ros2sc_source_ws_env "$default_ws"
      return 0
    fi
    _ros2sc_warn "Default workspace '${default_ws}' is no longer registered; sourcing /opt/ros instead."
  fi

  if _ros2sc_source_default_distro; then
    return 0
  fi

  if [[ -n "${ROS2SC_DEFAULT_DISTRO:-}" ]]; then
    _ros2sc_warn "Could not source /opt/ros/${ROS2SC_DEFAULT_DISTRO} (not installed?)."
  fi
  return 1
}

# ---------------------------------------------------------------------------
# Helper: current active workspace name (for prompts / scripts).
# ---------------------------------------------------------------------------
ros2sc_active_ws() {
  print -r -- "${ROS2SC_ACTIVE_WS:-${ROSWS_ACTIVE_WS:-}}"
}

# ===========================================================================
#  fzf interactive selector
# ===========================================================================
_ros2sc_ws_fzf() {
  _ros2sc_require fzf "Install it from https://github.com/junegunn/fzf" || return 1
  _ros2sc_load_workspaces
  if (( ${#ros2sc_workspaces} == 0 )); then
    _ros2sc_warn "No registered workspaces. Use 'rosws add <name>' or 'rosws scan'."
    return 1
  fi

  # Fields: name <TAB> distro <TAB> path <TAB> marker
  # Field 1 (name) is kept clean for reliable extraction; display reorders it.
  local -a rows
  local name ws_distro ws_path marker; local -a ws_parents
  local active_ws="$(ros2sc_active_ws)"
  for name in ${(ko)ros2sc_workspaces}; do
    _ros2sc_parse_ws "$name"
    if [[ "$name" == "$active_ws" ]]; then
      marker="${ROS2SC_C_GREEN}●${ROS2SC_C_RESET}"
    else
      marker=" "
    fi
    rows+=( "${name}"$'\t'"${ws_distro}"$'\t'"${ws_path/#$HOME/~}"$'\t'"${marker}" )
  done

  local preview='
    path=$(printf "%s" {3} | sed "s#^~#'"$HOME"'#");
    echo "Workspace : "{1};
    echo "Distro    : "{2};
    echo "Path      : $path";
    echo;
    if git -C "$path" rev-parse >/dev/null 2>&1; then
      echo "── git ──────────────";
      git -C "$path" -c color.status=always status -sb 2>/dev/null | head -n 20;
      echo;
    fi
    echo "── src packages ─────";
    if [ -d "$path/src" ]; then
      find "$path/src" -maxdepth 4 -name package.xml 2>/dev/null | sed "s#$path/src/##; s#/package.xml##" | head -n 40;
    else
      echo "(not built / no src)";
    fi'

  local selection
  selection=$(printf '%s\n' "${rows[@]}" | _ros2sc_fzf \
    --no-multi \
    --delimiter='\t' \
    --with-nth='4,1,2,3' \
    --nth=1 \
    --prompt='workspace> ' \
    --header="Enter: activate   ● = currently active" \
    --preview="$preview")

  [[ -z "$selection" ]] && return 0
  local picked="${selection%%$'\t'*}"
  _ros2sc_activate_ws "$picked"
}

# ===========================================================================
#  rosws subcommand implementations
# ===========================================================================
_ros2sc_rosws_add() {
  local ws_name="$1" distro="$2"; shift 2 2>/dev/null
  local -a parents=( "$@" )

  [[ -z "$ws_name" ]] && ws_name="${PWD:t}"
  if [[ -z "$distro" ]]; then
    distro="${ROS_DISTRO:-$ROS2SC_DEFAULT_DISTRO}"
    [[ -z "$distro" ]] && { _ros2sc_err "No distro given and none could be detected."; return 1; }
  elif (( ! ${ROS2SC_KNOWN_DISTROS[(Ie)$distro]} )); then
    _ros2sc_warn "'${distro}' is not a known ROS 2 distro name (adding anyway)."
  fi

  if [[ "$ws_name" == *:* || "$ws_name" == */* || "$ws_name" == *[[:space:]]* ]]; then
    _ros2sc_err "Workspace name may not contain ':', '/' or whitespace."
    return 1
  fi

  _ros2sc_load_workspaces
  if [[ -n "${ros2sc_workspaces[$ws_name]}" && -z "${ros2sc_force}" ]]; then
    _ros2sc_warn "Workspace '${ws_name}' already exists. Use 'rosws add ${ws_name} --force' to overwrite."
    return 1
  fi
  # Drop any existing entry with the same name.
  _ros2sc_rosws_rm "$ws_name" >/dev/null 2>&1

  local parents_str="" p
  for p in $parents; do
    parents_str+=":${$(readlink -f "${p/#\~/$HOME}")/#$HOME/~}"
  done
  printf "%s:%s%s:%s\n" "$ws_name" "$distro" "$parents_str" "${PWD/#$HOME/~}" >> "${ROS2SC_WS_FILE}"
  # Keep the file sorted for stable listings/completion.
  local tmp; tmp=$(mktemp "${TMPDIR:-/tmp}/rosws.XXXXXX")
  command sort -o "$tmp" "${ROS2SC_WS_FILE}" && command cat "$tmp" >| "${ROS2SC_WS_FILE}" && command rm -f "$tmp"
  _ros2sc_ok "Added workspace '${ws_name}' [${distro}] -> ${PWD}"
}

_ros2sc_rosws_rm() {
  local ws_name="$1"
  [[ -z "$ws_name" ]] && { _ros2sc_err "Specify a workspace to remove."; return 1; }
  local tmp; tmp=$(mktemp "${TMPDIR:-/tmp}/rosws.XXXXXX")
  if command sed -n "/^${ws_name}:.*\$/!p" "${ROS2SC_WS_FILE}" >| "$tmp" \
     && command cp "$tmp" "${ROS2SC_WS_FILE}" && command rm -f "$tmp"; then
    _ros2sc_ok "Removed workspace '${ws_name}'."
  else
    _ros2sc_err "Failed to remove '${ws_name}'."
    return 1
  fi
}

_ros2sc_rosws_list() {
  _ros2sc_load_workspaces
  if (( ${#ros2sc_workspaces} == 0 )); then
    _ros2sc_info "No registered workspaces yet."
    return 0
  fi
  _ros2sc_info "Registered workspaces:"
  local name ws_distro ws_path active pstr p; local -a ws_parents
  local maxlen=0
  for name in ${(k)ros2sc_workspaces}; do (( ${#name} > maxlen )) && maxlen=${#name}; done
  local active_ws="$(ros2sc_active_ws)"
  for name in ${(ko)ros2sc_workspaces}; do
    _ros2sc_parse_ws "$name"
    active=""
    [[ "$name" == "$active_ws" ]] && active=" ${ROS2SC_C_GREEN}(active)${ROS2SC_C_RESET}"
    pstr=""
    for p in $ws_parents; do pstr+="${p} --> "; done
    printf "  %-${maxlen}s  ${ROS2SC_C_DIM}[%s]${ROS2SC_C_RESET} %s%s%s\n" \
      "$name" "$ws_distro" "$pstr" "${ws_path/#$HOME/~}" "$active"
  done
}

_ros2sc_rosws_show() {
  local ws_name="$1"
  [[ -z "$ws_name" ]] && { _ros2sc_err "Specify a workspace."; return 1; }
  _ros2sc_load_workspaces
  local ws_distro ws_path; local -a ws_parents
  if ! _ros2sc_parse_ws "$ws_name"; then
    _ros2sc_err "No workspace named '${ws_name}'."
    return 1
  fi
  print -r -- "${ROS2SC_C_BOLD}${ws_name}${ROS2SC_C_RESET}"
  print -r -- "  path   : ${ws_path}"
  print -r -- "  distro : ${ws_distro}"
  if (( ${#ws_parents} )); then
    print -r -- "  overlays:"
    local i; for ((i=1; i<=${#ws_parents}; i++)); do print -r -- "    $i. ${ws_parents[$i]}"; done
  else
    print -r -- "  overlays: none"
  fi
}

_ros2sc_rosws_path() {
  _ros2sc_load_workspaces
  local ws_distro ws_path; local -a ws_parents
  _ros2sc_parse_ws "$1" && print -r -- "$ws_path"
}

_ros2sc_rosws_cd() {
  local ws_name="$1" subdir="$2"
  _ros2sc_load_workspaces
  local ws_distro ws_path; local -a ws_parents
  if [[ -z "$ws_name" ]]; then
    ws_name="$(ros2sc_active_ws)"
    [[ -z "$ws_name" ]] && { _ros2sc_err "No active workspace."; return 1; }
  fi
  if ! _ros2sc_parse_ws "$ws_name"; then
    _ros2sc_err "Unknown workspace '${ws_name}'."
    return 1
  fi
  cd "${ws_path}${subdir:+/$subdir}"
}

_ros2sc_rosws_clean() {
  _ros2sc_load_workspaces
  local name ws_distro ws_path; local -a ws_parents
  local -a dead
  for name in ${(k)ros2sc_workspaces}; do
    _ros2sc_parse_ws "$name"
    [[ -d "$ws_path" ]] || dead+=( "$name" )
  done
  if (( ${#dead} == 0 )); then
    _ros2sc_ok "All workspace directories exist. Nothing to clean."
    return 0
  fi
  _ros2sc_warn "Removing ${#dead} stale workspace(s): ${dead[*]}"
  local name; for name in $dead; do _ros2sc_rosws_rm "$name" >/dev/null; done
  _ros2sc_ok "Done."
}

_ros2sc_rosws_default() {
  local sub="$1"
  if [[ -z "$sub" ]]; then
    if [[ -s "${ROS2SC_DEFAULT_FILE}" ]]; then
      _ros2sc_info "Default workspace: $(<"${ROS2SC_DEFAULT_FILE}")"
    else
      _ros2sc_info "No default workspace set."
    fi
    return 0
  fi
  if [[ "$sub" == "unset" ]]; then
    : >| "${ROS2SC_DEFAULT_FILE}"
    _ros2sc_ok "Default workspace cleared."
    return 0
  fi
  # 'set <name>' or just '<name>'.
  local name="$sub"
  [[ "$sub" == "set" ]] && name="$2"
  [[ -z "$name" ]] && { _ros2sc_err "Specify a workspace name."; return 1; }
  _ros2sc_load_workspaces
  if [[ -z "${ros2sc_workspaces[$name]}" ]]; then
    _ros2sc_err "Workspace '${name}' is not registered."
    return 1
  fi
  print -r -- "$name" >| "${ROS2SC_DEFAULT_FILE}"
  _ros2sc_ok "Default workspace set to '${name}'."
  _ros2sc_activate_ws "$name"
}

_ros2sc_rosws_distro() {
  local distro="$1"
  [[ -z "$distro" ]] && { _ros2sc_err "Specify a distro."; return 1; }
  if [[ -f "/opt/ros/${distro}/setup.zsh" ]]; then
    source "/opt/ros/${distro}/setup.zsh"
    _ros2sc_ok "Sourced /opt/ros/${distro}."
  else
    _ros2sc_err "ROS distro '${distro}' is not installed."
    return 1
  fi
}

# Scan a directory tree for candidate ROS 2 workspaces and register/activate via fzf.
_ros2sc_rosws_scan() {
  _ros2sc_require fzf || return 1
  local root="${1:-$HOME}"
  _ros2sc_info "Scanning '${root}' for ROS 2 workspaces..."
  # A workspace is a dir that contains a 'src' dir or an 'install' dir.
  local finder="command find"
  command -v fd >/dev/null 2>&1 && finder="command fd -H -t d -d 6"
  local -a candidates
  candidates=( ${(f)"$(command find "$root" -maxdepth 5 \( -name build -o -name install -o -name log -o -name .git -o -name node_modules \) -prune -o -type d -name src -print 2>/dev/null | sed 's#/src$##' | sort -u)"} )
  if (( ${#candidates} == 0 )); then
    _ros2sc_warn "No candidate workspaces found under '${root}'."
    return 1
  fi
  local picked
  picked=$(printf '%s\n' "${candidates[@]}" | _ros2sc_fzf \
    --prompt='register workspace> ' \
    --header="Enter: register (cwd-based name) + activate" \
    --preview='echo {}; echo; ls -la {} 2>/dev/null | head -n 30')
  [[ -z "$picked" ]] && return 0
  ( cd "$picked" && rosws add )
  _ros2sc_load_workspaces
  _ros2sc_activate_ws "${picked:t}"
}

_ros2sc_rosws_usage() {
  command cat <<EOF
${ROS2SC_C_BOLD}rosws${ROS2SC_C_RESET} — manage ROS 2 workspaces (ros2-supercharged v${ROS2SC_VERSION})

Usage: rosws [command] [args]

  (no args)                       Open the fzf workspace selector
  <workspace>                     Activate the given workspace
  activate <workspace>            Activate the given workspace
  add [<name>] [<distro>] [parents...]
                                  Register \$PWD (name defaults to dir name,
                                  distro defaults to \$ROS_DISTRO). Trailing
                                  paths are overlay (underlay) workspaces.
  rm <workspace>                  Remove a registered workspace
  list                            List all registered workspaces
  show <workspace>                Show details of a workspace
  path <workspace>                Print the workspace path
  cd [<workspace>] [<subdir>]     cd into a workspace (active one by default)
  clean                           Drop workspaces whose dir no longer exists
  scan [<dir>]                    fzf-discover workspaces under <dir> (default \$HOME)
  default [set <ws> | unset]      Get/set/unset the auto-activated default workspace
  distro <distro>                 Source /opt/ros/<distro> only
  domain <0-250>                  Set + persist \$ROS_DOMAIN_ID
  rmw <impl>                      Set + persist \$RMW_IMPLEMENTATION (fzf if omitted)
  --force                         Allow overwrite (with add)
  -v | --version                  Print version
  help                            Show this help
EOF
}

# ===========================================================================
#  rosws dispatcher
# ===========================================================================
rosws() {
  emulate -L zsh
  setopt local_options no_nomatch

  # Pull out --force anywhere in the args.
  typeset -g ros2sc_force=""
  local -a args=()
  local a
  for a in "$@"; do
    case "$a" in
      -f|--force) ros2sc_force=1 ;;
      *) args+=( "$a" ) ;;
    esac
  done
  set -- "${args[@]}"

  local cmd="$1"
  case "$cmd" in
    ""|fzf|select)        _ros2sc_ws_fzf ;;
    -v|--version)         print -r -- "rosws (ros2-supercharged) ${ROS2SC_VERSION}" ;;
    -h|--help|help)       _ros2sc_rosws_usage ;;
    add)                  shift; _ros2sc_rosws_add "$@" ;;
    rm|remove)            _ros2sc_rosws_rm "$2" ;;
    list|ls)              _ros2sc_rosws_list ;;
    show)                 _ros2sc_rosws_show "$2" ;;
    path)                 _ros2sc_rosws_path "$2" ;;
    cd)                   _ros2sc_rosws_cd "$2" "$3" ;;
    clean)                _ros2sc_rosws_clean ;;
    scan)                 _ros2sc_rosws_scan "$2" ;;
    default)              shift; _ros2sc_rosws_default "$@" ;;
    distro)               _ros2sc_rosws_distro "$2" ;;
    domain)               rosdomain "$2" ;;
    rmw)                  rosrmw "$2" ;;
    activate)             _ros2sc_load_workspaces; _ros2sc_activate_ws "$2" ;;
    *)
      _ros2sc_load_workspaces
      if [[ -n "${ros2sc_workspaces[$cmd]}" ]]; then
        _ros2sc_activate_ws "$cmd"
      else
        _ros2sc_err "Unknown workspace or command: '${cmd}'. Try 'rosws help'."
        return 1
      fi
      ;;
  esac
  unset ros2sc_force
}
