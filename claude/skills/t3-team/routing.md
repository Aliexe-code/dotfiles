# Routing: free models first, Opus reviews everything

Used by `delegate-and-review` (inside T3) and by `t3-team`. Opus picks the model, never the worker.

## 1. Classify the task
| Type | Examples |
| --- | --- |
| `bugfix` | fix a bug whose cause is known, make a failing test pass |
| `tests` | write or extend tests, regression tests |
| `implement` | new function or feature from a clear spec, CI/config/scripts written from a spec |
| `mechanical` | renames, moves, formatting, doc comments, applying exact edits you already worked out |
| `scout` | read-only: map code, gather facts (use the best `overall` free model) |

## 2. Escalation chain (one step at a time)
1. **Best free model for that type** in `free-models.md` (this folder). Only models scoring 0.5 or more for the type count.
2. **Second-best free model** for that type.
3. **Haiku 5.5** (`claudeAgent`, `claude-haiku-5-5`, effort medium).
4. **Sonnet 5.5** (`claudeAgent`, `claude-sonnet-5-5`, effort medium; high for tricky logic).
5. **Opus does it itself.**

**Every brief must make failure hard:** goal, files the worker may touch, acceptance criteria
written as checks, the facts you already looked up (versions, paths, error text), and the exact
command it must run before reporting ("do not report done until `<cmd>` passes; paste its output").

**When a result fails your review or checks, first decide why:**
- **Misunderstanding** (wrong files, broke a stated rule, solved a different problem): rewrite the
  brief more precisely, add the real error output, and give the **same model one more try** in the
  same thread (`t3_thread_send`, so it keeps what it tried). At most one guided retry per model.
- **Capability** (understood the task but the logic defeats it, same check keeps failing), a
  second failure, an error, a timeout, or a rate/usage limit (429, "usage limit",
  `FreeUsageLimitError`): move **one step up** the chain with the failure notes.
- **Take the wheel:** if the guidance you would have to write is essentially the fix itself
  (the exact code), or Sonnet has failed, do it yourself. A defect of 1-2 lines you may also
  fix yourself at any step.

**Skip steps:**
- Private repo (path under `~/work`, or the user says private/client code): skip 1-2, start at Haiku. Never use `-free` models or `big-pickle` there.
- No free model scores 0.5+ for the type: start at Haiku.
- Security-sensitive logic (auth, secrets, crypto, permissions), concurrency, data migrations: start at Sonnet; Opus reviews line by line.
- `free-models.md` missing or empty: use `opencode/deepseek-v4.1-flash-free`, then `opencode/hy4-flash-free`.

## 3. Review every result, whoever did it
Free model, Haiku or Sonnet: read the real diff or files, run the project's checks yourself, and check edits stayed inside the files the worker owned. Never pass on a worker's claim that tests pass without running them.

## 4. Record the outcome (keeps the scoreboard honest)
After each reviewed delegation to a free model, append one line to `~/.local/share/freebench/live.tsv`
(create it with the header `date	model	task	outcome` if missing):
`<YYYY-MM-DD>	<model>	<type>	<pass|fixed|fail>`
pass = accepted as is; fixed = accepted after you fixed a line or two; fail = escalated.
At the end of a session with new lines, run `python3 -I ~/.local/share/freebench/scoreboard.py` to refresh `free-models.md`.

## 5. Fixed roles in t3-team
| Role | Model |
| --- | --- |
| Orchestrator, planner, integrator | Opus 5.5 High |
| Scout | best `overall` free model (Haiku on private repos) |
| Implementer | chain above, by task type |
| QA | chain above with type `tests` |
| Reviewer | Sonnet 5.5 High; a different model family from the implementer. Opus reviews risky diffs itself too. |

The OpenCode Go plan (`opencode-go/*`) is over its monthly limit until it resets: do not use those models until the user says it has reset.
