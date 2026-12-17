#!/usr/bin/env bash
# SessionStart hook: print the main checkout's PROGRESS.md so every session
# (including ones in .claude/worktrees/*) starts from the same handoff notes.
dir="${CLAUDE_PROJECT_DIR:-$PWD}"
common=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
f="$(dirname "$common")/PROGRESS.md"
[ -f "$f" ] || exit 0
echo "## Handoff from the last session ($f)"
cat "$f"
