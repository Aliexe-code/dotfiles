# T3 Code CLI helpers: t3use t3ask t3more t3ls t3show t3gui t3help

typeset -g _T3H_CFG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/t3-helper"
typeset -g _T3H_SETTINGS="$_T3H_CFG_DIR/settings"
typeset -g _T3H_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/t3-helper"

# Load settings (create with defaults if missing) into T3H_* globals.
_t3h_load() {
  if [[ ! -f $_T3H_SETTINGS ]]; then
    mkdir -p "$_T3H_CFG_DIR" || return 1
    printf '%s\n' 'T3H_PROVIDER=claude' 'T3H_CLAUDE_MODEL=claude-sonnet-5-5' \
      'T3H_OPENCODE_MODEL=opencode/muse-ember-1.1-free' > "$_T3H_SETTINGS"
  fi
  typeset -g T3H_PROVIDER=claude T3H_CLAUDE_MODEL=claude-sonnet-5-5 T3H_OPENCODE_MODEL=opencode/muse-ember-1.1-free
  source "$_T3H_SETTINGS"
}

_t3h_save() {
  mkdir -p "$_T3H_CFG_DIR" || return 1
  printf '%s\n' "T3H_PROVIDER=$T3H_PROVIDER" "T3H_CLAUDE_MODEL=$T3H_CLAUDE_MODEL" \
    "T3H_OPENCODE_MODEL=$T3H_OPENCODE_MODEL" > "$_T3H_SETTINGS"
}

# Normalize provider name: prints claude|opencode, returns 1 if invalid.
_t3h_norm() {
  case "$1" in
    c|claude) print -r -- claude ;;
    o|opencode) print -r -- opencode ;;
    *) return 1 ;;
  esac
}

_t3h_pid() {
  case "$1" in
    claude) print -r -- claudeAgent ;;
    opencode) print -r -- opencode ;;
  esac
}

_t3h_model() {
  case "$1" in
    claude) print -r -- "$T3H_CLAUDE_MODEL" ;;
    opencode) print -r -- "$T3H_OPENCODE_MODEL" ;;
  esac
}

_t3h_project() {
  git rev-parse --show-toplevel 2>/dev/null || print -r -- "$PWD"
}

_t3h_lastfile() {
  local key="${1//[^A-Za-z0-9._-]/_}"
  print -r -- "$_T3H_CACHE_DIR/last-thread-$key"
}

_t3h_ensure_project() {
  local proj="$1"
  t3 thread list --project "$proj" >/dev/null 2>&1 && return 0
  t3 project add "$proj" >/dev/null 2>&1 || true
  return 0
}

# Run a t3 command, tee output, capture thread id from "Thread <id>" line.
# Args: <project> <cmd...>. Saves id to last-thread file.
_t3h_run_and_save() {
  local proj="$1"; shift
  local tmp rc id
  tmp="$(mktemp)" || return 1
  "$@" 2>&1 | tee "$tmp"
  rc=${pipestatus[1]}
  id="$(sed -n 's/^Thread \([^[:space:]]*\).*/\1/p' "$tmp" | head -n1)"
  rm -f -- "$tmp"
  if [[ -n $id ]]; then
    mkdir -p "$_T3H_CACHE_DIR" && print -r -- "$id" > "$(_t3h_lastfile "$proj")"
  fi
  return $rc
}

t3use() {
  _t3h_load || return 1
  local prov
  if (( $# == 0 )); then
    print "provider: $T3H_PROVIDER  model: $(_t3h_model "$T3H_PROVIDER")"
    print "  claude:   $T3H_CLAUDE_MODEL"
    print "  opencode: $T3H_OPENCODE_MODEL"
    return 0
  fi
  if (( $# > 2 )); then print -u2 "usage: t3use [claude|opencode] [model]"; return 2; fi
  prov="$(_t3h_norm "$1")" || { print -u2 "t3use: unknown provider '$1' (use claude|opencode, or c|o)"; return 2; }
  T3H_PROVIDER="$prov"
  if [[ -n $2 ]]; then
    case "$prov" in
      claude) T3H_CLAUDE_MODEL="$2" ;;
      opencode) T3H_OPENCODE_MODEL="$2" ;;
    esac
  fi
  _t3h_save || return 1
  print "provider: $T3H_PROVIDER  model: $(_t3h_model "$T3H_PROVIDER")"
}

t3ask() {
  _t3h_load || return 1
  local prov="$T3H_PROVIDER" model="" effort="" opt
  local OPTIND=1
  while getopts ":p:m:e:" opt; do
    case "$opt" in
      p) prov="$(_t3h_norm "$OPTARG")" || { print -u2 "t3ask: unknown provider '$OPTARG'"; return 2; } ;;
      m) model="$OPTARG" ;;
      e) effort="$OPTARG" ;;
      *) print -u2 "usage: t3ask [-p claude|opencode] [-m model] [-e effort] <prompt...>"; return 2 ;;
    esac
  done
  shift $((OPTIND-1))
  [[ -z $model ]] && model="$(_t3h_model "$prov")"

  local msg proj
  if (( $# > 0 )); then
    msg="$*"
  elif [[ ! -t 0 ]]; then
    msg="-"
  else
    print -u2 "t3ask: no prompt given"; return 2
  fi
  proj="$(_t3h_project)"
  _t3h_ensure_project "$proj"

  local -a cmd
  cmd=(t3 thread start --wait --provider "$(_t3h_pid "$prov")" --model "$model")
  [[ -n $effort ]] && cmd+=(--option "effort=$effort")
  cmd+=("$proj" "$msg")
  _t3h_run_and_save "$proj" "${cmd[@]}"
}

t3more() {
  local thread="" opt
  local OPTIND=1
  while getopts ":t:" opt; do
    case "$opt" in
      t) thread="$OPTARG" ;;
      *) print -u2 "usage: t3more [-t thread-id] <prompt...>"; return 2 ;;
    esac
  done
  shift $((OPTIND-1))

  local proj lf msg
  proj="$(_t3h_project)"
  lf="$(_t3h_lastfile "$proj")"
  if [[ -z $thread ]]; then
    [[ -s $lf ]] && thread="$(<"$lf")"
    if [[ -z $thread ]]; then
      print -u2 "t3more: no saved thread for $proj (run t3ask first, or use -t <thread-id>)"
      return 1
    fi
  else
    mkdir -p "$_T3H_CACHE_DIR" && print -r -- "$thread" > "$lf"
  fi

  if (( $# > 0 )); then
    msg="$*"
  elif [[ ! -t 0 ]]; then
    msg="-"
  else
    print -u2 "t3more: no prompt given"; return 2
  fi
  t3 thread send --wait "$thread" "$msg"
}

t3ls() {
  t3 thread list --project "$(_t3h_project)"
}

t3show() {
  local thread="${1:-}" lf
  if [[ -z $thread ]]; then
    lf="$(_t3h_lastfile "$(_t3h_project)")"
    [[ -s $lf ]] && thread="$(<"$lf")"
    if [[ -z $thread ]]; then
      print -u2 "t3show: no thread id given and none saved for this project"
      return 1
    fi
  fi
  t3 thread show "$thread"
}

t3gui() {
  local target="${1:-$(_t3h_project)}"
  local appimage="$HOME/Applications/T3-Code-x86_64.AppImage"
  if ! pgrep -x t3code >/dev/null && [[ -x $appimage ]]; then
    (T3CODE_HOME="$HOME/.t3-desktop" setsid "$appimage" >/dev/null 2>&1 &)
    sleep 5
  fi
  if ! t3 app "$target"; then
    print -u2 "t3gui: could not open the T3 Code desktop app (not running or not installed)."
    print -u2 "  Get the AppImage: https://github.com/pingdotgg/t3code/releases"
    print -u2 "  Then: chmod +x T3-Code*.AppImage && ./T3-Code*.AppImage"
    return 1
  fi
}

t3help() {
  cat <<'EOF'
t3use [c|o|claude|opencode] [model]  show / switch provider (and set its model)
t3ask [-p prov] [-m model] [-e effort] <prompt>  new thread in this project (stdin ok)
t3more [-t thread-id] <prompt>       follow up on last thread (stdin ok)
t3ls                                 list threads for this project
t3show [thread-id]                   show given or last thread
t3gui [path]                         open project in T3 Code desktop app
t3flow [-n width] [-p profile] [-y] <goal>  durable team workflow (approve plan in the app)
Settings: ~/.config/t3-helper/settings   Last thread: ~/.cache/t3-helper/
EOF
}

# Start the durable team workflow (~/.t3/workflows/team.ts) for the current repo.
# usage: t3flow [-n width] [-p profile] [-y] "<goal>"   (-y = skip plan approval)
t3flow() {
  local width=2 profile="" yes=false opt
  local OPTIND=1
  while getopts ":n:p:y" opt; do
    case "$opt" in
      n) width="$OPTARG" ;; p) profile="$OPTARG" ;; y) yes=true ;;
      *) print -u2 'usage: t3flow [-n width] [-p profile] [-y] "<goal>"'; return 2 ;;
    esac
  done
  shift $((OPTIND-1))
  (( $# )) || { print -u2 't3flow: no goal given'; return 2; }
  local proj; proj="$(_t3h_project)"; _t3h_ensure_project "$proj"
  local input; input="$(python3 -I -c 'import json,sys; a=sys.argv
d={"project":a[1],"goal":a[2],"width":int(a[3]),"unattended":a[5]=="true"}
if a[4]: d["profile"]=a[4]
print(json.dumps(d))' "$proj" "$*" "$width" "$profile" "$yes")" || return 1
  t3 workflow start team --input "$input" --key "team-$(date +%Y%m%d-%H%M%S)"
}
