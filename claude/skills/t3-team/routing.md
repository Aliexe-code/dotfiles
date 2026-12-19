# Routing: free models first, then Codex, then Claude; Opus reviews everything

Used by `delegate-and-review` (inside T3) and by `t3-team`. Opus picks the model, never the worker.
The goal is to spend Claude quota last: free OpenCode models and Codex (ChatGPT plan) run on other quotas.

## 0. Check which providers are paused
Read `~/.local/state/t3-routing/paused.tsv` (`provider<TAB>until<TAB>reason`; `until` is an ISO
time or `manual`). Skip every provider listed whose `until` is `manual` or still in the future.
Run `t3limits` once at the start of a team run: it asks Codex and the free models, records any usage
limit with its reset time, and removes pauses that are over. Run `t3limits <provider>` when a
delegate fails without a clear reason: T3 often reports only "turn cut short". On a private project run `t3limits codex`.
Providers: `opencode-free` (`opencode/*-free`, `big-pickle`), `opencode-go` (`opencode-go/*`), `codex`.
- When a delegate fails with a rate or usage limit (429, "usage limit", "rate limit",
  `FreeUsageLimitError`, "You've hit your usage limit"), add or update that provider's line: run
  `t3limits --force <provider>`, which writes the reset time. Edit the file by hand only for `opencode-go`.
- When the user says a provider has reset, delete its line.

## 1. Classify the task
| Type | Examples |
| --- | --- |
| `bugfix` | fix a bug whose cause is known, make a failing test pass |
| `tests` | write or extend tests, regression tests |
| `implement` | new function or feature from a clear spec, CI/config/scripts written from a spec |
| `mechanical` | renames, moves, formatting, doc comments, applying exact edits you already worked out |
| `scout` | read-only: map code, gather facts (use the best `overall` free model) |

## 2. Escalation chain (one step at a time, skipping paused providers)
1. **Best free model for that type** in `free-models.md` (this folder). Only models scoring 0.5 or more for the type count.
2. **Second-best free model** for that type.
3. **Codex** (`codex`, `gpt-6-luna`). `reasoningEffort`: `low` for mechanical and scout, `medium`
   for bugfix/tests/implement, `high` for tricky logic. If `gpt-6-luna` is refused or missing, use `gpt-5.6-luna`.
4. **Haiku 5.5** (`claudeAgent`, `claude-haiku-5-5`, effort medium). Mechanical and scout tasks only;
   for bugfix/tests/implement go straight from Codex to Sonnet.
5. **Sonnet 5.5** (`claudeAgent`, `claude-sonnet-5-5`, effort medium; high for tricky logic).
6. **Opus does it itself.**

Codex notes: it reads `AGENTS.md`, not `CLAUDE.md`, so the brief must carry every rule the worker
needs. It loads skills from `~/.agents/skills`, not `~/.claude/skills`. Its catalog can list names
without descriptions, so name the skill in the brief (`$test-audit`) instead of expecting it to choose one.
OpenCode notes: it uses `~/.agents/skills` too, but only skills allowed in `opencode.jsonc`
(`tdd`, `diagnosing-bugs`, `test-audit`). Pass the brief with `isolation: "shared"` as for any worker.

**Every brief must make failure hard:** goal, files the worker may touch, acceptance criteria
written as checks, the facts you already looked up (versions, paths, error text), and the exact
command it must run before reporting ("do not report done until `<cmd>` passes; paste its output").

**When a result fails your review or checks, first decide why:**
- **Misunderstanding** (wrong files, broke a stated rule, solved a different problem): rewrite the
  brief more precisely, add the real error output, and give the **same model one more try** in the
  same thread (`t3_thread_send`, so it keeps what it tried). At most one guided retry per model.
- **Capability** (understood the task but the logic defeats it, same check keeps failing), a
  second failure, an error, a timeout, or a rate/usage limit (429, "usage limit",
  `FreeUsageLimitError`): move **one step up** the chain with the failure notes (and record a limit in `paused.tsv`, section 0).
- **Take the wheel:** if the guidance you would have to write is essentially the fix itself
  (the exact code), or Sonnet has failed, do it yourself. A defect of 1-2 lines you may also
  fix yourself at any step.

**Skip steps:**
- Private repo (path under `~/work`, or the user says private/client code): skip 1-2, start at Codex (paid plan, not a free tier). Never use `-free` models or `big-pickle` there.
- No free model scores 0.5+ for the type: start at Codex.
- Security-sensitive logic (auth, secrets, crypto, permissions), concurrency, data migrations: start at Sonnet; Opus reviews line by line.
- `free-models.md` missing or empty: use `opencode/deepseek-v4.1-flash-free`, then `opencode/hy4-flash-free`.

## 3. Review every result, whoever did it
Free model, Haiku or Sonnet: read the real diff or files, run the project's checks yourself, and check edits stayed inside the files the worker owned. Never pass on a worker's claim that tests pass without running them.

Test tasks: do not accept new tests until a key one has failed on a deliberately broken copy
(`test-audit` skill). Zero tests run is not a pass.

## 4. Record the outcome (keeps the scoreboard honest)
After each reviewed delegation to a free model (not Codex or Claude: the file feeds the free-model scoreboard), append one line to `~/.local/share/freebench/live.tsv`
(create it with the header `date	model	task	outcome` if missing):
`<YYYY-MM-DD>	<model>	<type>	<pass|fixed|fail>`
pass = accepted as is; fixed = accepted after you fixed a line or two; fail = escalated.
At the end of a session with new lines, run `python3 -I ~/.local/share/freebench/scoreboard.py` to refresh `free-models.md`.

Many free models tie at 1.00 on the benchmark, where speed alone decides the rank. Treat a tie as
"not yet told apart" and trust `live.tsv` outcomes more. Before changing the chain or a default
model, use the `workflow-evaluation` skill: same tasks, same start, fresh sessions, failures counted.

## 5. Fixed roles in t3-team
| Role | Model |
| --- | --- |
| Orchestrator, planner, integrator | Opus 5.5 High |
| Scout | best `overall` free model; Codex `low` when OpenCode is paused or the repo is private |
| Implementer | chain above, by task type |
| QA | chain above with type `tests` |
| Reviewer | a different model family from the implementer: Codex `gpt-6-luna` high reviews Claude or free-model work; Sonnet 5.5 High reviews Codex work. Opus reviews risky diffs itself too. |
