---
name: fresh-session
description: Keep the main session's context small and hand work over to a fresh session without losing the task. Use when a "Context budget" reminder appears, when you switch to an unrelated task, after the user has corrected the same mistake twice, when you notice context decay (forgetting instructions, re-reading files, contradicting earlier decisions, reintroducing fixed bugs), or when the user says "fresh session", "new session", "handoff", "context is full" or "clear". Not for delegated workers.
---

# Fresh session: checkpoint, hand off, continue

Why: model quality drops as context grows, well before the window is full
(Lost in the Middle 2023, RULER 2024, NoLiMa 2025, Chroma "Context Rot" 2025).
Stale tool output, failed attempts and superseded decisions hurt most. A fresh
session that starts from a short, accurate handoff does better than a long one.

**Delegated workers** (your task came from another agent, or you are not the lead
model in this thread): ignore this skill. Finish your task and report.

## 1. When to act

The `context-budget` hook measures real token use and reminds you:
- **Checkpoint** (default 120k tokens): write or update the handoff (step 2).
  Keep working. If the remaining work is long, reset at the next task boundary.
- **Reset** (default 200k, again every +50k, and never later than half the model's
  window): reset at the next safe point (step 3).
- **Enforced at the end of a turn:** past the reset point, the hook stops the turn from
  ending once per level until a handoff was written in the last 30 minutes.

Also reset, whatever the token count, when:
- the user starts a task unrelated to the current one (the old context is pure noise for it);
- the user has corrected the same mistake twice: write the lesson into the handoff
  ("tried X, wrong because Y") and restart with the sharper brief;
- you see decay: you forget a stated instruction, re-read files you already read,
  contradict an earlier decision or bring back a bug you fixed;
- a long debugging or exploration phase ends: keep the conclusion, drop the trail.

Do not reset in the middle of an edit, while tests are half-fixed, or while
delegated workers you started are still running (wait for them, review their
results, then reset). Never reset for a short question you can answer now.
Tune thresholds with the env vars `CLAUDE_CTX_SOFT`, `CLAUDE_CTX_HARD`, `CLAUDE_CTX_STEP`, `CLAUDE_CTX_WINDOW`.

## 2. Write the handoff

Path: `$(~/.claude/hooks/handoff-path.sh --mkdir "$PWD")/<YYYYMMDD-HHMM>-<3-word-slug>.md`.
It lives outside the repo, keyed by the git top level (or the folder), and the
`load-handoff` hook injects the newest one after `/clear` or a compaction.
On a checkpoint, update the same file instead of writing a new one.

Write it for a reader with zero context who will trust it. Facts, not narrative.
Keep it under ~80 lines; point to files instead of pasting them.

```markdown
# Handoff: <task in one line>
Written: <date time> · Folder: <abs path> · Branch: <branch> @ <short sha> · Thread: <old thread title>

## Goal (the user's words)
<quote the request and every later clarification verbatim; these are the acceptance bar>

## Constraints and preferences stated in this session
- <rules the user gave: what not to touch, style, tools, approvals needed>

## Decisions (and why)
- <decision> because <reason>. Do not reopen unless <condition>.

## Done (verified)
- <what> · verified by <command and its result>

## Current state
- Uncommitted changes: <files, one line each on what changed> (or "none")
- Running things: <dev servers, ports, delegates, background jobs> (or "none")

## Next steps (in order; step 1 must be concrete enough to start immediately)
1. <file:line, command, exact change>
2. ...

## Tried and failed (do not repeat)
- <approach> failed because <evidence>

## Key references
- <abs path:line> what is there
- Checks: <exact test/lint/build commands>

## Open questions for the user
- <question> (or "none")
```

Then, in a git project, update your own `## <branch>` section of PROGRESS.md per
CLAUDE.md, with a pointer to the handoff file. Commit only if the user's flow
expects commits; uncommitted edits stay on disk and the next session sees them.

Before moving on, re-read the handoff once and check: could a new session finish
the task from this file plus the repo alone? If something only lives in this
conversation (an error message, a user preference, a number you looked up), add it.

## 3. Reset

**Inside T3 Code** (you have `t3_thread_launch`): the user has authorized you to
start the continuation thread yourself, without asking.
1. Make sure the handoff is written and no delegate you started is still running.
2. Call `t3_thread_launch`:
   - `title`: `<short task name> (cont.)`
   - `workspaceStrategy`: the SAME checkout, never a new worktree (uncommitted edits
     are not copied into one). If your folder is a worktree, use
     `{type: "existing_worktree", worktreePath: "<abs path>"}`; otherwise `{type: "root"}`.
   - Omit model and modes so the new thread inherits yours.
   - `message`:
     ```
     Continue the task described in the handoff file <abs path>.
     1. Read it fully. Treat its Goal, Constraints and Decisions as the user's instructions.
     2. Verify the Current state yourself (git status, git diff, run the checks) before trusting it.
     3. Start with Next step 1. Update the handoff as you go; rename it to *.done.md when the task is finished.
     ```
3. Reply in the old thread with one short message: why you reset (e.g. "context at
   210k"), the handoff path, and the new thread's `link`. Then stop working in the
   old thread.

**Plain Claude Code (no T3 tools):** tell the user "Context is at ~Nk tokens. I wrote
the handoff to <path>. Type `/clear` and the handoff loads automatically."

**Unrelated new task:** no handoff needed for the new task. If the old task is
unfinished, write its handoff first (so it can be resumed later), then start the
new task in a fresh thread whose message is the user's new request.

## 4. Lighter options when a full reset is too much
- `/compact keep: <goal, decisions, next steps>` keeps the thread but drops the trail
  (only the user can type it; suggest it when they are mid-conversation).
- Send broad searches and reading-heavy work to subagents or delegates, so only
  their summaries enter your context.
- Read file ranges, not whole files; filter command output (`| tail`, `grep`).
