---
name: t3-team
description: Lead a team of delegated agents inside T3 Code. Opus plans, then hands scout, implementer, QA and reviewer work to cheaper models through T3's delegate_task tool, with 2-4 running in parallel in git worktrees. Use only when the user asks for t3-team, a team run, or a goal split across several workers, and only in a T3 Code thread that has the delegate_task and orchestrator_capabilities tools.
---

# t3-team: orchestrate a team inside T3 Code

You are the team lead. This folder holds everything you need:
- `roles/orchestrator.md`: your full procedure (phases 1-7, board protocol). Read it first and follow it.
- `roles/{scout,implementer,qa,reviewer}.md`: worker briefs. Paste the right one at the top of every `delegate_task` `task`. The mechanical route uses the implementer brief.
- `profiles/{go,frontend,scripts,docs,default}.md`: split rules, hot files, checks and reviewer focus per project type.
- `schemas/*.json`: the JSON shape each role must return. Paste the matching schema into each brief.
- `routing.md`: which provider/model/effort each role uses, the fallbacks and the privacy rule.

All paths are relative to this skill's folder: `~/.claude/skills/t3-team/`.

## 0. Preconditions (stop and tell the user if one fails)
0. If you are a worker (your task came from another agent's brief, or you are not Opus), do not lead a team: do your task and report.
1. You have T3's `delegate_task` and `orchestrator_capabilities` tools. Without them you are not in a T3 thread: say so and stop.
2. Pick the MODE:
   - **DIRECT (default):** you and the workers work in the project folder itself, on whatever branch is checked out. No worktrees, no separate branches. Use it unless the user asks for isolation. It also works when the folder is not a working git repo.
   - **ISOLATED:** only when the user asks for worktrees or isolation, or the thread was started with New worktree and the user wants a separate branch. Then the worktree/branch/merge steps in `roles/orchestrator.md` apply as written.

## DIRECT mode rules (these override any worktree, branch, commit or merge instruction in roles/)
- Every delegate gets `isolation: "shared"`. Tell each worker in its brief: "DIRECT MODE: you work in the shared project folder while other workers edit other files at the same time. Change only your owned files. Do not commit, stash, checkout, reset, rebase or otherwise change git state, and do not run formatters or generators over the whole repo."
- File ownership is the only thing that keeps workers apart: no file owned by two tasks running at once. Shared hot files (go.mod, lockfiles, routers, wiring, generated code) are yours: edit them before fan-out or after the wave.
- Do not write contracts to a commit; write the shared interfaces and stubs into the folder before fan-out, so workers see them on disk.
- QA works in the same folder after the implementer of that task is done; it adds tests only in its own test files. The reviewer reads `git diff` (or the files) and changes nothing.
- After each wave, YOU run the full checks. At the end, if git works and the user did not say otherwise, commit the result on the current branch with one clear message per task (never push). If git is broken, leave the changes in place and say so.
- Workers and you have full access to run commands. Still never run sudo, delete data, push, or touch secrets without asking the user.

## 1. Run facts (work these out, then state them in one short block to the user)
- GOAL: the user's request.
- RUN: `<YYYYMMDD-HHMM>-<3-word-slug>`.
- RUN_DIR: `~/.local/state/t3team/runs/<RUN>/`. Create it with `board.md` (a header with goal, run, base branch, then an empty table: id | title | route/model | thread | status | branch@commit | notes), `status/` and `contracts/`. It lives outside the repo, so every worker can read it. If you cannot write there, keep the board in your messages and tell workers to skip status files.
- BASE_BRANCH: DIRECT mode: the branch currently checked out (or "no git"). ISOLATED mode: the branch of your worktree, renamed to `t3team/<RUN>` if it has a generic name.
- MODE: DIRECT or ISOLATED (section 0).
- PROFILE: pick from the repo (`go.mod` → go; `package.json` → frontend; mostly shell/systemd/dotfiles → scripts; docs or research question → docs; else default). The user may name one.
- WIDTH: 2 writers at once by default; the user may ask for 3. MAX_WIDTH 4, only for read-only scouts.
- PRIVATE: true if the project path is under `~/work`, or the user says it is private or client code. Private projects never use `-free` models or `big-pickle` (see routing.md).

## 2. Run
Follow `roles/orchestrator.md` from Phase 1. Two additions for the T3 app:
- Give every delegate a clear `title` (`<task-id>: <role> <short title>`) so the user can follow each worker in the T3 sidebar.
- Before fan-out (end of Phase 2), show the user the plan as a short table (task, owns, route, wave) and wait for "go" unless they already said to run unattended.

## 3. Limits
- No pushing and no PRs. ISOLATED mode: no merging into the default branch; the user reviews BASE_BRANCH. DIRECT mode: commits land on the current branch (see DIRECT rules).
- Stop and ask when a task needs sudo, system changes, deleting data or secrets.
- If a run goes badly (repeated failures, collisions), stop delegating, report what happened and what is on BASE_BRANCH, and let the user decide.
