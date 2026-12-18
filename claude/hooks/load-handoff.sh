#!/usr/bin/env bash
set +e
input=$(cat 2>/dev/null)
python3 -I - "$input" "$(dirname "$(readlink -f "$0")")/handoff-path.sh" <<'PY' 2>/dev/null || true
import datetime, glob, json, os, subprocess, sys
try:
    event=json.loads(sys.argv[1]); source=event.get('source'); cwd=event.get('cwd') or os.getcwd()
    d=subprocess.check_output([sys.argv[2],cwd],text=True,stderr=subprocess.DEVNULL).strip()
    files=[p for p in glob.glob(os.path.join(d,'*.md')) if not p.endswith('.done.md')]
    if not files: raise SystemExit
    p=max(files,key=os.path.getmtime); age=datetime.datetime.now().timestamp()-os.path.getmtime(p)
    if age>24*60*60: raise SystemExit
    if source in ('clear','compact'):
        with open(p) as f: content=f.read()
        print(f'## Session handoff ({p})\n\n{content}\n\nVerify this state (git status, git diff, run the checks) before continuing. Rename the file to *.done.md once the task it describes is finished.')
    elif source in ('startup','resume'):
        date=datetime.datetime.fromtimestamp(os.path.getmtime(p)).strftime('%Y-%m-%d %H:%M')
        print(f'A session handoff from {date} exists: {p}. Read it only if the user asks to continue earlier work or the first message points to it.')
except BaseException: pass
PY
exit 0
