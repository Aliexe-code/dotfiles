// t3team as a durable T3 workflow.
// Opus plans (in its own worktree, which becomes the integration branch), you approve,
// then each task runs implementer -> QA -> reviewer in parallel worktrees, routed to
// cheaper models, and Opus merges each wave. Never pushes, never touches the default branch.
// Role texts and profiles come from ~/.claude/skills/t3-team (single source of truth).
import { readFileSync, mkdirSync, appendFileSync, writeFileSync, existsSync } from "node:fs";
import { execFile } from "node:child_process";
import { homedir } from "node:os";
import { join } from "node:path";

const { workflow, step, agent, ask, stop, title, within } = T3;

const SKILL = join(homedir(), ".claude/skills/t3-team");
const STATE = join(homedir(), ".local/state/t3team/runs");

// ---------- models / routing (mirrors routing.md) ----------
type Model = { instanceId: string; model: string; options?: { id: string; value: string }[] };
const claude = (model: string, effort: string): Model => ({
  instanceId: "claudeAgent",
  model,
  options: [{ id: "effort", value: effort }],
});
const free = (model: string): Model => ({ instanceId: "opencode", model });
const OPUS = claude("claude-opus-5-5", "high");
const SONNET = claude("claude-sonnet-5-5", "medium");
const SONNET_HIGH = claude("claude-sonnet-5-5", "high");
const HAIKU = claude("claude-haiku-5-5", "medium");
const codex = (effort: string): Model => ({
  instanceId: "codex",
  model: "gpt-6-luna",
  options: [{ id: "reasoningEffort", value: effort }],
});
const FALLBACK_FREE = ["opencode/deepseek-v4.1-flash-free", "opencode/hy4-flash-free"];
type FreePicks = { [k: string]: readonly string[] };

// Free models first (best two for the task type from free-models.md), then Codex, then Haiku
// (mechanical only), Sonnet, Opus. Private repos skip the free models. Providers listed in
// ~/.local/state/t3-routing/paused.tsv (usage limits) are skipped.
const chainFor = (kind: string, priv: boolean, picks: FreePicks, paused: readonly string[]): Model[] => {
  const frees =
    priv || paused.includes("opencode-free")
      ? []
      : (picks[kind]?.length ? picks[kind] : FALLBACK_FREE).slice(0, 2).map(free);
  const cx = paused.includes("codex") ? [] : [codex(kind === "mechanical" ? "low" : "medium")];
  return [...frees, ...cx, ...(kind === "mechanical" ? [HAIKU] : []), SONNET, OPUS];
};
const kindOf = (route: string) => (route === "mechanical" ? "mechanical" : "implement");
const implModel = (route: string, priv: boolean, attempt: number, picks: FreePicks, paused: readonly string[]): Model => {
  const chain = chainFor(kindOf(route), priv, picks, paused);
  return chain[Math.min(attempt, chain.length - 1)];
};
// The reviewer comes from a different model family than the implementer. While Codex is paused,
// Sonnet's own work goes to Opus, so a model never reviews itself.
const reviewerFor = (impl: Model, paused: readonly string[]): Model => {
  if (impl.instanceId !== "codex" && !paused.includes("codex")) return codex("high");
  return impl.model === SONNET.model ? OPUS : SONNET_HIGH;
};
// Used when the first reviewer crashes or times out, so a task is never merged unreviewed.
const backupReviewer = (first: Model): Model => (first.model === SONNET_HIGH.model ? OPUS : SONNET_HIGH);
const PAUSED = join(homedir(), ".local/state/t3-routing/paused.tsv");
const readPaused = (): string[] => {
  try {
    return readFileSync(PAUSED, "utf8")
      .split("\n")
      .slice(1)
      .map((l) => l.split("\t"))
      .filter(([prov, until]) => prov && until && (until.trim() === "manual" || Date.parse(until) > Date.now()))
      .map(([prov]) => prov.trim());
  } catch {
    return [];
  }
};

// ---------- schemas ----------
const Payload = Schema.Struct({
  project: Schema.String, // absolute path of a T3 project (git repo)
  goal: Schema.String,
  baseRef: Schema.optional(Schema.String), // default: the repo's current branch, resolved by the planner
  profile: Schema.optional(Schema.String), // go | frontend | scripts | docs | default (auto if omitted)
  width: Schema.optional(Schema.Number), // parallel task pipelines, default 2, max 4
  private: Schema.optional(Schema.Boolean), // true = never use free OpenCode models
  unattended: Schema.optional(Schema.Boolean), // true = skip the plan approval question
});

const Task = Schema.Struct({
  id: Schema.String,
  title: Schema.String,
  spec: Schema.String,
  owns: Schema.Array(Schema.String),
  reads: Schema.Array(Schema.String),
  wave: Schema.Number,
  route: Schema.Literals(["mechanical", "implementer"]),
  acceptance: Schema.Array(Schema.String),
  checks: Schema.Array(Schema.String),
});
const Plan = Schema.Struct({
  profile: Schema.String,
  baseBranch: Schema.String,
  baseCommit: Schema.String,
  setup: Schema.Array(Schema.String),
  checks: Schema.Array(Schema.String),
  tasks: Schema.Array(Task),
  notes: Schema.String,
});
const TaskResult = Schema.Struct({
  status: Schema.Literals(["done", "blocked", "failed"]),
  branch: Schema.String,
  commit: Schema.String,
  files_changed: Schema.Array(Schema.String),
  checks_run: Schema.Array(Schema.Struct({ cmd: Schema.String, ok: Schema.Boolean })),
  notes: Schema.String,
});
const QaReport = Schema.Struct({
  verdict: Schema.Literals(["pass", "fail"]),
  commit: Schema.String, // commit that contains the implementation plus QA's tests
  failing: Schema.Array(Schema.String),
  evidence: Schema.String,
});
const Review = Schema.Struct({
  verdict: Schema.Literals(["approve", "changes"]),
  findings: Schema.Array(
    Schema.Struct({
      severity: Schema.Literals(["blocker", "major", "minor"]),
      file: Schema.String,
      issue: Schema.String,
    }),
  ),
});
const Integration = Schema.Struct({
  ok: Schema.Boolean,
  commit: Schema.String,
  merged: Schema.Array(Schema.String),
  skipped: Schema.Array(Schema.String),
  checks_run: Schema.Array(Schema.Struct({ cmd: Schema.String, ok: Schema.Boolean })),
  notes: Schema.String,
});
const Outcome = Schema.Struct({
  id: Schema.String,
  state: Schema.Literals(["ready", "failed"]),
  commit: Schema.String,
  models: Schema.String,
  notes: Schema.String,
});
const Texts = Schema.Struct({
  implementer: Schema.String,
  qa: Schema.String,
  reviewer: Schema.String,
  scout: Schema.String,
  routing: Schema.String,
  profiles: Schema.Record(Schema.String, Schema.String),
  free: Schema.Record(Schema.String, Schema.Array(Schema.String)),
  paused: Schema.Array(Schema.String),
  board: Schema.String,
});

// ---------- helpers (pure) ----------
const read = (p: string) => readFileSync(join(SKILL, p), "utf8");
const list = (xs: readonly string[]) => (xs.length ? xs.map((x) => `- ${x}`).join("\n") : "- (none)");
const taskBlock = (t: typeof Task.Type, plan: typeof Plan.Type) =>
  `## Your task: ${t.id}: ${t.title}\n${t.spec}\n\nFiles you own (only these may change):\n${list(t.owns)}\n\nFiles to read:\n${list(t.reads)}\n\nAcceptance criteria:\n${list(t.acceptance)}\n\nCheck commands:\n${list([...plan.setup, ...t.checks, ...plan.checks])}`;
const boardNote = (board: string, line: string) => {
  mkdirSync(board, { recursive: true });
  appendFileSync(join(board, "board.md"), `${line}\n`);
};

// Asks the providers whether they are out of quota and updates paused.tsv. Never fails the run.
const providerOf = (m: Model) =>
  m.instanceId === "codex" ? "codex" : m.model.startsWith("opencode/") ? "opencode-free" : undefined;
const checkLimits = (providers: readonly string[]) =>
  Effect.promise(
    () =>
      new Promise<string>((resolve) =>
        execFile(join(homedir(), ".local/bin/t3limits"), [...providers], { timeout: 120_000 }, (err, out) =>
          resolve(String(out).trim() || `limit check did not run: ${err?.message ?? "no output"}`),
        ),
      ),
  );

// ---------- workflow ----------
workflow(
  "team",
  { version: 5, payload: Payload, asks: { plan: "Approve team plan" } },
  Effect.fn(function* (p, run) {
    const width = Math.max(1, Math.min(4, p.width ?? 2));
    const priv = p.private ?? p.project.startsWith(join(homedir(), "work") + "/");
    yield* title(`team: ${p.goal.slice(0, 120)}`);

    // Before any routing: skip providers that are out of quota, and bring back those that recovered.
    const limits = yield* step(
      "check-limits",
      { returns: Schema.String },
      checkLimits(priv ? ["codex"] : ["codex", "opencode-free"]),
    );
    const texts = yield* step(
      "load-texts",
      { returns: Texts },
      Effect.sync(() => {
        const board = join(STATE, `wf-${run.id.replace(/[^A-Za-z0-9._-]/g, "_")}`);
        mkdirSync(join(board, "status"), { recursive: true });
        if (!existsSync(join(board, "board.md")))
          writeFileSync(join(board, "board.md"), `# t3team workflow run\n\nGoal: ${p.goal}\nProject: ${p.project}\nRun: ${run.id}\n\nProviders:\n${limits}\n\n`);
        const profiles: Record<string, string> = {};
        for (const n of ["go", "frontend", "scripts", "docs", "default"]) profiles[n] = read(`profiles/${n}.md`);
        const free: Record<string, string[]> = {};
        try {
          for (const line of read("free-models.md").split("\n")) {
            const m = line.match(/^- \*\*(\w+)\*\*: (.*)$/);
            if (m) free[m[1]] = [...m[2].matchAll(/`([^`]+)`/g)].map((x) => x[1]);
          }
        } catch {}
        return {
          free,
          paused: readPaused(),
          implementer: read("roles/implementer.md"),
          qa: read("roles/qa.md"),
          reviewer: read("roles/reviewer.md"),
          scout: read("roles/scout.md"),
          routing: read("routing.md"),
          profiles,
          board,
        };
      }),
    );

    // 1. Plan: Opus in its own worktree; that worktree's branch is the integration branch.
    const profileHint = p.profile
      ? `Use profile "${p.profile}".`
      : `Pick the profile (go, frontend, scripts, docs, default) from the repo.`;
    const plan = yield* agent("plan", {
      project: p.project,
      model: OPUS,
      title: `team plan: ${p.goal.slice(0, 60)}`,
      workspace: { type: "worktree", baseRef: p.baseRef ?? "HEAD", startFromOrigin: false },
      timeout: "1 hour",
      returns: Plan,
      brief: `You are the team lead of a durable T3 workflow. The workflow engine (not you) starts the workers, so do NOT use delegate_task for implementation. You may read the code yourself; keep it focused.

Goal: ${p.goal}

You are in your own git worktree. Its branch is the INTEGRATION branch: rename it to \`t3team/${run.id.replace(/[^A-Za-z0-9-]/g, "").slice(-12)}\` with \`git branch -m\`.

Do this:
1. Understand only the code the goal touches. ${profileHint}
2. Split the goal into the fewest independent tasks. Each task owns specific files; NO file is owned by two tasks. Shared hot files (manifests, lockfiles, wiring, routers, migration index) stay with you: create or edit them now.
3. Write and COMMIT the shared contracts (interfaces, types, stubs, package skeletons) on the integration branch, so workers' worktrees start from them. Workers branch from your last commit.
4. Waves: a task that needs another task's output goes in a later wave (wave numbers start at 1).
5. route: "mechanical" only for a fully specified edit in at most 3 files; otherwise "implementer".
6. Each task's spec must be self-contained: the worker sees only its spec, owned files and checks.
7. setup = commands a fresh worktree needs (e.g. \`go mod download\`); checks = the full project check commands.
${priv ? "This project is PRIVATE." : ""}
Return the plan with baseBranch = your branch name and baseCommit = its HEAD sha after committing.

Profiles:
${Object.entries(texts.profiles).map(([k, v]) => `### ${k}\n${v}`).join("\n")}`,
    });
    const pl = plan.value;
    yield* step(
      "board-plan",
      { returns: Schema.Void },
      Effect.sync(() =>
        boardNote(
          texts.board,
          `Integration branch: ${pl.baseBranch} @ ${pl.baseCommit}\nPlan thread: ${JSON.stringify(plan.thread)}\n\n| task | wave | route | owns |\n|---|---|---|---|\n${pl.tasks
            .map((t) => `| ${t.id} | ${t.wave} | ${t.route} | ${t.owns.join(", ")} |`)
            .join("\n")}\n`,
        ),
      ),
    );
    if (pl.tasks.length === 0) return yield* stop(`planner found nothing to do: ${pl.notes}`);

    // 2. Approval
    if (!p.unattended) {
      const ok = yield* ask("approve-plan", {
        kind: "plan",
        title: `Run ${pl.tasks.length} task(s) on ${pl.baseBranch}? ${pl.tasks.map((t) => t.id).join(", ")}`,
        choices: ["go", "stop"],
        data: pl,
        timeout: "3 days",
      });
      if (Option.isNone(ok) || ok.value.choice !== "go") return yield* stop("plan not approved");
    }

    // 3. One task pipeline: implement (escalate once) -> QA -> review -> one fix round.
    const pipeline = (t: typeof Task.Type) =>
      Effect.gen(function* () {
        const body = taskBlock(t, pl);
        // After a worker dies, record a usage limit so later runs and other threads skip that provider.
        const recheck = (name: string, m: Model) => {
          const provider = providerOf(m);
          if (!provider) return Effect.void;
          return step(
            `limits-${name}`,
            { returns: Schema.Void },
            Effect.map(checkLimits([provider]), (r: string) => boardNote(texts.board, `- ${name} failed, ${r}`)),
          );
        };
        const worker = (attempt: number) =>
          agent.try(`impl-${t.id}-${attempt}`, {
            project: p.project,
            model: implModel(t.route, priv, attempt, texts.free, texts.paused),
            title: `${t.id}: implement${attempt ? " (escalated)" : ""}`,
            workspace: { type: "worktree", baseRef: pl.baseBranch, startFromOrigin: false },
            timeout: "90 minutes",
            returns: TaskResult,
            brief: `${texts.implementer}\n\nRUN_DIR: ${texts.board}\nTask id: ${t.id}\n\n${body}`,
          });
        // Up to 3 steps of the chain (free, free, Haiku on normal repos); Opus integrates and reviews.
        let attempt = 0;
        let impl = yield* worker(0);
        let models = `impl ${implModel(t.route, priv, 0, texts.free, texts.paused).model}`;
        while ((impl.outcome === "failed" || impl.value.status !== "done") && attempt < 2) {
          if (impl.outcome === "failed")
            yield* recheck(`impl-${t.id}-${attempt}`, implModel(t.route, priv, attempt, texts.free, texts.paused));
          attempt += 1;
          impl = yield* worker(attempt);
          models += ` -> ${implModel(t.route, priv, attempt, texts.free, texts.paused).model}`;
        }
        if (impl.outcome === "failed" || impl.value.status !== "done") {
          const why = impl.outcome === "failed" ? impl.reason : impl.value.notes;
          return { id: t.id, state: "failed" as const, commit: "", models, notes: `implementer: ${why}` };
        }

        const qa = (n: number, commit: string) =>
          agent.try(`qa-${t.id}-${n}`, {
            project: p.project,
            model: SONNET,
            title: `${t.id}: QA${n ? " (re-check)" : ""}`,
            workspace: { type: "worktree", baseRef: commit, startFromOrigin: false },
            timeout: "60 minutes",
            returns: QaReport,
            brief: `${texts.qa}\n\nYour worktree already starts at the implementer's commit ${commit}. Commit your tests and return that commit (or ${commit} if you added none).\nRUN_DIR: ${texts.board}\nTask id: ${t.id}\n\n${body}`,
          });
        const review = (n: number, commit: string, model: Model, suffix = "") =>
          agent.try(`review-${t.id}-${n}${suffix}`, {
            project: p.project,
            model,
            title: `${t.id}: review${n ? " (re-check)" : ""}${suffix ? " (backup)" : ""}`,
            workspace: { type: "worktree", baseRef: commit, startFromOrigin: false },
            timeout: "45 minutes",
            returns: Review,
            brief: `${texts.reviewer}\n\nReview \`git diff ${pl.baseCommit}..${commit}\`. Implementer model: ${models}.\n\n${body}`,
          });

        // Reviews by a different model family than the author; one backup reviewer if the first one fails to run.
        const reviewed = (n: number, commit: string, author: Model) =>
          Effect.gen(function* () {
            const first = reviewerFor(author, texts.paused);
            models += `, review ${first.model}`;
            const one = yield* review(n, commit, first);
            if (one.outcome === "done") return one;
            yield* recheck(`review-${t.id}-${n}`, first);
            const second = backupReviewer(first);
            models += ` -> ${second.model}`;
            return yield* review(n, commit, second, "-backup");
          });
        const unreviewed = (commit: string, why: string) => ({
          id: t.id,
          state: "failed" as const,
          commit: "",
          models,
          notes: `not merged, no completed review of ${commit}: ${why}`,
        });

        let q = yield* qa(0, impl.value.commit);
        models += ", qa sonnet";
        let rv =
          q.outcome === "done" && q.value.verdict === "pass"
            ? yield* reviewed(0, q.value.commit, implModel(t.route, priv, attempt, texts.free, texts.paused))
            : undefined;
        if (q.outcome === "done" && rv && rv.outcome === "failed") return unreviewed(q.value.commit, rv.reason);
        const blocking =
          rv && rv.outcome === "done"
            ? rv.value.findings.filter((f) => f.severity !== "minor").map((f) => `${f.file}: ${f.issue}`)
            : [];
        const qaFailed = q.outcome === "failed" || q.value.verdict === "fail";
        if (qaFailed || blocking.length > 0) {
          const problems = q.outcome === "failed" ? [q.reason] : qaFailed ? [...q.value.failing, q.value.evidence] : blocking;
          const base = q.outcome === "done" ? q.value.commit : impl.value.commit;
          const fix = yield* agent.try(`fix-${t.id}`, {
            project: p.project,
            model: implModel(t.route, priv, attempt + 1, texts.free, texts.paused),
            title: `${t.id}: fix`,
            workspace: { type: "worktree", baseRef: base, startFromOrigin: false },
            timeout: "90 minutes",
            returns: TaskResult,
            brief: `${texts.implementer}\n\nYour worktree starts at ${base} (the implementation plus QA tests). Fix these problems, keep the tests, commit:\n${list(problems)}\n\nRUN_DIR: ${texts.board}\nTask id: ${t.id}\n\n${body}`,
          });
          models += `, fix ${implModel(t.route, priv, attempt + 1, texts.free, texts.paused).model}`;
          if (fix.outcome === "failed" || fix.value.status !== "done")
            return { id: t.id, state: "failed" as const, commit: "", models, notes: `fix failed: ${problems.join("; ")}` };
          q = yield* qa(1, fix.value.commit);
          if (q.outcome === "failed" || q.value.verdict === "fail")
            return { id: t.id, state: "failed" as const, commit: "", models, notes: "QA still failing after fix" };
          rv = yield* reviewed(1, q.value.commit, implModel(t.route, priv, attempt + 1, texts.free, texts.paused));
          if (rv.outcome === "failed") return unreviewed(q.value.commit, rv.reason);
          const still = rv.value.findings.filter((f) => f.severity !== "minor").map((f) => `${f.file}: ${f.issue}`);
          if (still.length > 0)
            return {
              id: t.id,
              state: "failed" as const,
              commit: "",
              models,
              notes: `not merged, review of ${q.value.commit} still blocking after fix: ${still.join("; ")}`,
            };
        }
        const minor = rv && rv.outcome === "done" ? rv.value.findings.map((f) => `${f.severity} ${f.file}: ${f.issue}`) : [];
        return {
          id: t.id,
          state: "ready" as const,
          commit: q.outcome === "done" ? q.value.commit : impl.value.commit,
          models,
          notes: minor.join("; "),
        };
      });

    // 4. Waves: tasks of a wave run in parallel (pool limit = width), then Opus integrates.
    const waves = [...new Set(pl.tasks.map((t) => t.wave))].sort((a, b) => a - b);
    const all: (typeof Outcome.Type)[] = [];
    let head = pl.baseCommit;
    for (const w of waves) {
      const tasks = pl.tasks.filter((t) => t.wave === w);
      const results = yield* Effect.all(
        tasks.map((t) => within(`t3team-writers-${width}`, { limit: width }, pipeline(t))),
        { concurrency: "unbounded" },
      );
      all.push(...results);
      yield* step(
        `board-wave-${w}`,
        { returns: Schema.Void },
        Effect.sync(() =>
          boardNote(texts.board, results.map((r) => `- wave ${w} ${r.id}: ${r.state} ${r.commit} (${r.models}) ${r.notes}`).join("\n")),
        ),
      );
      const ready = results.filter((r) => r.state === "ready");
      if (ready.length === 0) continue;
      const merged = yield* agent("integrate-" + w, {
        thread: plan.thread,
        timeout: "1 hour",
        returns: Integration,
        brief: `Wave ${w} is finished. On your integration branch ${pl.baseBranch}, merge these commits ONE AT A TIME in this order, running the full checks after each:\n${list(
          ready.map((r) => `${r.id}: ${r.commit}`),
        )}\nChecks: ${list([...pl.setup, ...pl.checks])}\nResolve trivial conflicts yourself. If a merge needs real rework, abort that merge, list it in skipped and explain in notes. Never push and never touch the default branch. Return the resulting HEAD commit.`,
      });
      head = merged.value.commit;
      yield* step(
        `board-merge-${w}`,
        { returns: Schema.Void },
        Effect.sync(() =>
          boardNote(texts.board, `- wave ${w} merged: ${merged.value.merged.join(", ")} -> ${merged.value.commit}; skipped: ${merged.value.skipped.join(", ") || "none"}; checks ${merged.value.ok ? "green" : "RED"}`),
        ),
      );
    }

    const summary = {
      integrationBranch: pl.baseBranch,
      head,
      board: join(texts.board, "board.md"),
      tasks: all,
      review: `git log --oneline ${pl.baseCommit}~1..${pl.baseBranch}   # then git diff <default>...${pl.baseBranch}`,
    };
    yield* step("board-done", { returns: Schema.Void }, Effect.sync(() => boardNote(texts.board, `\nDone. ${pl.baseBranch} @ ${head}`)));
    return summary;
  }),
);
