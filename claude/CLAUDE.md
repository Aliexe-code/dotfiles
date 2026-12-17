# Session handoff (all projects)
- PROGRESS.md lives in the MAIN checkout root (not in a worktree): `$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")/PROGRESS.md`. It is git-ignored and loaded automatically at session start by a hook.
- Several sessions share it. Each session owns ONE section headed `## <branch name>`. On "wrap up" (or before a session ends after real work): re-read the file right before writing, then replace only your own section with: date, worktree path, done, in progress (with file paths), next steps, open questions (max 15 lines). Never edit or delete other sections; delete your own once its branch is merged.
- It is a session scratchpad. Project-level handoff docs (e.g. docs/handoff-open-tasks.md) still win where they exist; update those per the project's rules.

# Parallel sessions
- Work only in your own worktree and branch; never edit files in the main checkout or another session's worktree. Exception: T3 Code delegation and t3-team runs in DIRECT mode work in the project folder itself; workers there edit only the files they own and never change git state.
- When starting a ticket, check its `Status:` line and the `## <branch>` sections in PROGRESS.md; if another session already claims it, stop and tell me.
- Before merging into the shared branch: fetch, rebase/merge the latest shared branch, rerun the tests you touched, then merge. One merge at a time.
- Shared resources (test database, migrations, dev-server ports, staging deploys): say what you are about to use; pick a dev-server port no other session is using.

# Model delegation (all projects)
- Before doing any self-contained task a cheaper model can handle (small code fixes, OS/shell and config work, drafts, summaries, rewrites), invoke the `delegate-and-review` skill and follow it: Haiku or Sonnet does the work, you review the real result, then fix it yourself or send it back once, whichever costs fewer tokens. Skip this when you are yourself a delegated worker (your task came from another agent, or you are Sonnet/Haiku): do the work, never delegate further.
