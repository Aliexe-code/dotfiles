#!/usr/bin/env bash
set +e
mkdir_flag=
if [[ ${1-} == --mkdir ]]; then
  mkdir_flag=1
  shift
fi
cwd=${1:-$PWD}
root=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)
if [[ -z $root ]]; then
  root=$(python3 -I - "$cwd" <<'PY' 2>/dev/null
import os, sys
try: print(os.path.abspath(sys.argv[1]))
except Exception: pass
PY
)
fi
key=${root//\//-}
base=${XDG_STATE_HOME:-$HOME/.local/state}
dir="$base/claude-handoff/$key"
if [[ -n $mkdir_flag ]]; then mkdir -p "$dir" 2>/dev/null; fi
printf '%s\n' "$dir"
exit 0
