#!/usr/bin/env bash
set +e
# Context-budget hook (UserPromptSubmit, PostToolUse): measures this session's real context
# from the transcript and reminds the model to checkpoint/reset (see the fresh-session skill).
# The hook input arrives on stdin and can be large (PostToolUse carries the tool output), so
# python reads stdin itself instead of taking it as an argument (Linux caps one at 128 KB).
script=$(cat <<'PY'
import json, os, sys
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
                usage=x['message']['usage']; break
        except Exception: pass
    if usage is None: raise SystemExit
    context=sum(int(usage.get(k,0) or 0) for k in ('input_tokens','cache_creation_input_tokens','cache_read_input_tokens'))
    soft=int(os.getenv('CLAUDE_CTX_SOFT','120000')); hard=int(os.getenv('CLAUDE_CTX_HARD','200000')); step=int(os.getenv('CLAUDE_CTX_STEP','50000'))
    level=0 if context<soft else 1 if context<hard else 2+(context-hard)//step
    path=os.path.join(os.getenv('XDG_STATE_HOME',os.path.expanduser('~/.local/state')),'context-budget',str(sid))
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
python3 -I -c "$script" 2>/dev/null || true
exit 0
