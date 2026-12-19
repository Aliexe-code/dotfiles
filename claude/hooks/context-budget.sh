#!/usr/bin/env bash
set +e
# On Stop it also enforces the reset: once per level past the reset point, the turn may not end
# until a handoff file was written recently, so long threads never lose their progress.
# Context-budget hook (UserPromptSubmit, PostToolUse, Stop): measures this session's real context
# from the transcript and reminds the model to checkpoint/reset (see the fresh-session skill).
# The hook input arrives on stdin and can be large (PostToolUse carries the tool output), so
# python reads stdin itself instead of taking it as an argument (Linux caps one at 128 KB).
script=$(cat <<'PY'
import glob, json, os, subprocess, sys, time
try:
    event=json.loads(sys.stdin.read()); sid=event.get('session_id'); tp=event.get('transcript_path')
    if event.get('agent_id') or not sid or not tp: raise SystemExit
    with open(tp,'rb') as f:
        f.seek(0,2); end=f.tell(); f.seek(max(0,end-2*1024*1024)); data=f.read()
    usage=None
    for line in reversed(data.splitlines()):
        try:
            x=json.loads(line)
            if x.get('type')=='assistant' and not x.get('isSidechain') and isinstance(x.get('message',{}).get('usage'),dict):
                usage=x['message']['usage']; model=str(x['message'].get('model','')); break
        except Exception: pass
    if usage is None: raise SystemExit
    context=sum(int(usage.get(k,0) or 0) for k in ('input_tokens','cache_creation_input_tokens','cache_read_input_tokens'))
    soft=int(os.getenv('CLAUDE_CTX_SOFT','120000')); hard=int(os.getenv('CLAUDE_CTX_HARD','200000')); step=int(os.getenv('CLAUDE_CTX_STEP','50000'))
    # Never later than half the window: matters for models with a small window.
    window=int(os.getenv('CLAUDE_CTX_WINDOW','0')) or (200000 if 'haiku-4' in model else 1000000)
    if hard>window//2: hard=window//2; soft=min(soft,hard*6//10)
    level=0 if context<soft else 1 if context<hard else 2+(context-hard)//step
    path=os.path.join(os.getenv('XDG_STATE_HOME',os.path.expanduser('~/.local/state')),'context-budget',str(sid))
    if event.get('hook_event_name')=='Stop':
        if level<2 or event.get('stop_hook_active'): raise SystemExit
        mark=path+'.stop'
        try:
            with open(mark) as f: done=int(f.read())
        except Exception: done=0
        if level<=done: raise SystemExit
        # The shell may have moved to another folder, so also look under the folder the session started in.
        dirs={event.get('cwd') or os.getcwd(), os.getenv('CLAUDE_PROJECT_DIR') or os.getcwd()}
        found=[p for c in dirs for p in glob.glob(os.path.join(subprocess.check_output([sys.argv[1],c],text=True).strip(),'*.md'))]
        fresh=any(time.time()-os.path.getmtime(p)<1800 for p in found)
        os.makedirs(os.path.dirname(path),exist_ok=True)
        with open(mark,'w') as f: f.write(str(level))
        if fresh: raise SystemExit
        print(json.dumps({'decision':'block','reason':f'Context is ~{round(context/1000)}k tokens, past the {hard//1000}k reset point, and no recent handoff exists. Use the fresh-session skill now: write the handoff file, then continue unfinished work in a new thread (in T3 Code start it yourself with t3_thread_launch; otherwise tell the user to type /clear). If delegates are still running, write the handoff only and reset after they finish. If nothing is unfinished, still write a short handoff and tell the user to start the next task in a new thread. Delegated workers: ignore this and give your final report again, unchanged.'}))
        raise SystemExit
    try:
        with open(path) as f: stored=int(f.read())
    except Exception: stored=0
    if level==0 and stored>0:
        os.makedirs(os.path.dirname(path),exist_ok=True)
        with open(path,'w') as f: f.write('0')
    elif level>stored:
        os.makedirs(os.path.dirname(path),exist_ok=True)
        with open(path,'w') as f: f.write(str(level))
        k=round(context/1000)
        if level==1:
            msg=f'Context budget: ~{k}k tokens in this session (checkpoint at {soft//1000}k, reset at {hard//1000}k). Quality drops as context grows. Use the fresh-session skill: write or update the handoff file now, and start a fresh session at the next task boundary if this task will run much longer. Delegated workers: ignore this and finish your task.'
        else:
            msg=f'Context budget: ~{k}k tokens, past the {hard//1000}k reset point. Use the fresh-session skill now: finish the current small step, write the handoff, and continue in a fresh session. Delegated workers: ignore this and finish your task.'
        print(json.dumps({'hookSpecificOutput':{'hookEventName':event.get('hook_event_name'),'additionalContext':msg}}))
except BaseException: pass
PY
)
python3 -I -c "$script" "$(dirname "$(readlink -f "$0")")/handoff-path.sh" 2>/dev/null || true
exit 0
