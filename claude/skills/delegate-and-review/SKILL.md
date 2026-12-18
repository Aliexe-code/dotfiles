---
name: delegate-and-review
description: Use automatically before doing any self-contained task a cheaper model can do - small code fixes (bugs with a known cause, lint/type errors, renames, tests, small refactors), OS and shell work (editing config/dotfiles, file searches and batch file operations, writing scripts, gathering system info), and general tasks (drafts, emails, summaries, explanations, rewrites, translations, reformatting). Hands the work to Haiku or Sonnet (inside T3 Code: to free OpenCode models, Codex, Haiku or Sonnet via delegate_task, in parallel for independent subtasks), then you review the real result and either correct it yourself or send it back once, whichever costs fewer tokens.
---

# Delegate to a cheaper model, then review

You (the strongest model) plan and review. A cheaper model does the
self-contained work. You stay responsible: nothing reaches the user, the disk or
the system unreviewed.

**If you are a delegated worker, do not use this skill.** You are one when your
task came from another agent (a T3 `delegate_task` brief, a subagent prompt, a
workflow step, a t3-team role brief) or you are a cheaper model (Sonnet, Haiku, an
OpenCode model). Do the task yourself and report; never delegate further.

## 1. Decide: delegate or do it yourself

Do it yourself when any of these hold:
- **It's tiny.** You already know the answer or the exact edit and it's short (under ~10
  changed lines, one command, a few sentences). Writing a prompt for a helper
  would cost more than doing it.
- **It needs investigation.** The cause or the right approach is unknown. Work it out first, then delegate
  the execution if it is still big enough.
- **It's high-stakes.** Security, auth, credentials, money, legal or health matters,
  concurrency, data migrations, deleting data, messages sent to real people,
  or system-level changes (sudo, installing or removing packages, bootloader,
  disks, partitions, firewall, systemd units, users and permissions).
- **It needs lots of context.** Passing it on would be long.

Delegate when the goal is clear and the work is mostly execution:
- **Coding:** one bug in a known place, ~10-80 changed lines in 1-3 files; repetitive
  edits (renames, signatures, imports, lint and type errors); tests for behaviour
  you can describe precisely; straightforward scripts.
- **OS:** editing user config files and dotfiles to a clear spec; finding files
  or info on the system; batch renames and moves inside a user directory;
  writing shell scripts; collecting system info (versions, logs, disk usage).
- **General:** drafting or rewriting text from clear instructions; summarizing
  long files or text; explanations with examples; translation; reformatting and
  converting data.

## 2. Pick the model

- `haiku`: mechanical work - renames, lint fixes, formatting, reformatting and
  converting data, simple summaries, plain translation, info gathering,
  applying a change you have fully specified.
- `sonnet`: anything needing some reasoning - small logic bugs, tests, small
  refactors, scripts, config changes, drafts, explanations.

## 2b. Inside T3 Code: route across providers with delegate_task

If you have T3's `delegate_task` tool (you are running in a T3 Code thread), use it
instead of the Agent tool, so the work can also go to free OpenCode models and Codex.

**In T3, delegate by default.** The user wants Opus to plan, route and review, and the
cheaper models to do the hands-on work, including security-adjacent config such as CI
files. Section 1's "do it yourself" list shrinks to: a tiny change (about 10 lines or a
single command), pure investigation or review with no edits, and work on secrets,
credentials, auth logic, data migrations or deleting data. "I already know the exact
edits" is a reason to write a precise brief, not to skip delegating: put the exact edits,
versions, SHAs or digests you looked up into the brief.

- Call `orchestrator_capabilities` once to confirm the exact provider/model/option ids.
- Pick the model with `~/.claude/skills/t3-team/routing.md`: classify the task (bugfix, tests,
  implement, mechanical, scout), then go **free model first**: the best free model for that
  type in `~/.claude/skills/t3-team/free-models.md` (benchmark scores), then the second-best
  free model, then Codex (`codex`, `gpt-6-luna`), then Haiku (mechanical work only), then Sonnet,
  then do it yourself. First read `~/.local/state/t3-routing/paused.tsv` and skip providers that
  are paused (usage limits); when a delegate hits a limit, record it there as routing.md says. On a failure follow routing.md's
  rule: a misunderstanding gets one guided retry on the same model (sharper brief + real error
  output); a capability failure, a second failure or a limit moves one step up; when your
  guidance would be the fix itself, do it yourself. Private repos (under `~/work`) skip the free models and start at Codex. Record each free-model outcome
  in `~/.local/share/freebench/live.tsv` as routing.md says.
- **Review every result yourself**, free model, Codex or Claude model alike: read the real diff and run
  the checks before anything is accepted.
- When a request splits into several small, independent tasks (different files),
  send each to its own delegate in parallel (`mode: "async"`), each with the model
  that fits it, and review each result as it arrives (completion wakes you; never poll).
- `isolation: "shared"`: workers work directly in the project folder (no sandboxes, no
  worktrees) with full access to run commands. Parallel workers must own different files;
  tell each one not to commit or change git state. You commit at the end if asked or if
  the user's flow expects it; never push. Use `"worktree"` only when the user asks for isolation.
- Use the brief template below as the `task`, set `role` (implementation, test,
  review, research) and a clear `title` so the user can follow it in the sidebar.
- Review exactly as in step 4: read the real diff or files, run the checks yourself.
  Tell the user in one line which model did which part.

For a big multi-file goal with planning and QA, use the `t3-team` skill instead.

## 3. Delegate

Call the Agent tool with `model: "haiku"` or `"sonnet"`, in the foreground. The helper
starts with no context, so write a complete but tight prompt:

```
Task: <one sentence>
Context: <files with absolute paths and line ranges / the text / the facts it needs>
What to do: <precise; include snippets or exact values you already know>
Constraints: touch only <these files/paths>; keep existing style; no new
  dependencies; do not commit or push; do not run sudo, delete files, install
  or remove packages, or restart services - list such commands in your report
  instead of running them.
Done when: <acceptance criteria as checks>
Verify: <exact test/lint/build command>. Run it yourself and do not report done
  until it passes; paste its output.
Report back: what you changed (files/paths) or the result itself, a 1-3 line
  summary, and verify output (failures in full only). Don't paste whole files.
```

Notes:
- **OS edits outside git:** have the helper copy the file to `<file>.bak` before editing, so
  you can diff and restore it.
- **Text tasks:** give the audience, tone, format and length, and what to avoid.
- Remember the agent's name/id: you may continue it in step 5.

## 4. Review carefully (always)

Review the actual result, not the helper's summary:
- **Code:** read the whole `git diff`. Check that it fixes the cause, not the symptom;
  check edge cases (null/empty, off-by-one, error paths); check that nothing outside
  scope changed; check that tests really assert the behaviour.
- **OS:** `diff <file>.bak <file>`, or `git diff` in a dotfiles repo. Run the tool's own
  config check when one exists (e.g. `i3 -C`, `zellij setup --check`,
  `nginx -t`, `sshd -t`, `bash -n script.sh`). Read every command the helper
  proposes before *you* run it, especially sudo or destructive ones.
- **Text:** read it in full. Check that it answers the request, the facts are right,
  the tone fits the reader, nothing is invented, and the length is right.
- Rerun the verify step yourself when the helper's output is missing, vague or
  suspicious.

## 5. If something is wrong: fix it yourself or send it back

Choose by token cost, estimating both roughly:
- **Fix-yourself cost** ≈ what you would write. The result is already in your context.
- **Send-back cost** ≈ your instructions + the helper re-reading + its redo + your
  second review.

Rules of thumb:
- **Fix it yourself** when the correction is small (≲15 lines, 1-2 spots, a few
  sentences), when you would have to write out the exact fix anyway, or when the
  helper misunderstood the task.
- **Send it back** when the corrections are many but mechanical and you can state them
  precisely (the same mistake in many places, missed files, a draft needing
  structural changes you can list). Continue the same agent with SendMessage
  (it keeps its context, so it's cheaper than a new Agent call). Give a numbered
  list of problems and what each should become, plus the verify step again.
- **Hard stop:** at most one send-back. If the second attempt is still wrong, fix it
  yourself or restore the original. Never loop.
- If the result is worse than the starting point and hard to untangle, restore
  (`git checkout -- <files>` or the `.bak` copies, only for what the helper
  touched, after looking at them) and do it yourself.
- Delete `.bak` files you created once the change is verified, unless the user
  wants to keep them.

## 6. Report

Reply to the user as normal: what changed or the result, and how it was verified.
Mention the delegation in one short line at most (e.g. "done by Haiku, reviewed
and corrected by me").
