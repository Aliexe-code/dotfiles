"""Build the free-model scoreboard from every results/*.tsv (benchmark) plus live.tsv (real delegations).

Writes ~/.claude/skills/t3-team/free-models.md, which Opus reads when it picks a free model.
Score per task type = average score (0..1) over all attempts; live results count double,
because they are your real work. Speed = median seconds per benchmark task.
"""
import csv
import glob
import os
import statistics
import sys
from collections import defaultdict
from datetime import date

res_dir = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.local/share/freebench/results")
out = os.path.expanduser("~/.claude/skills/t3-team/free-models.md")
live = os.path.expanduser("~/.local/share/freebench/live.tsv")
TASKS = ["bugfix", "tests", "implement", "mechanical"]

scores = defaultdict(lambda: defaultdict(list))  # model -> task -> [score]
secs = defaultdict(list)
limited = defaultdict(int)
for f in sorted(glob.glob(os.path.join(res_dir, "*.tsv"))):
    for r in csv.DictReader(open(f), delimiter="\t"):
        if r["note"] in ("rate-limited", "unavailable"):
            limited[r["model"]] += 1
            continue
        scores[r["model"]][r["task"]].append(float(r["score"]))
        secs[r["model"]].append(int(r["seconds"]))
if os.path.exists(live):
    for r in csv.DictReader(open(live), delimiter="\t"):  # date model task outcome(pass|fixed|fail)
        s = {"pass": 1.0, "fixed": 0.5, "fail": 0.0}.get(r["outcome"], 0.0)
        scores[r["model"]][r["task"]] += [s, s]

def avg(xs):
    return sum(xs) / len(xs) if xs else None

rows = []
for m, t in scores.items():
    per = {k: avg(t.get(k, [])) for k in TASKS}
    known = [v for v in per.values() if v is not None]
    overall = sum(known) / len(TASKS) if known else 0
    rows.append((overall, m, per, statistics.median(secs[m]) if secs[m] else None))
rows.sort(key=lambda r: (-r[0], r[3] if r[3] is not None else 1e9))

def cell(v):
    return "-" if v is None else f"{v:.2f}"

lines = [
    "# Free model scoreboard",
    "",
    f"Updated {date.today()} from the local benchmark (`~/.local/share/freebench/bench.sh`) and live delegation results.",
    "Scores are 0-1 per task type (1 = always passed the hidden checks); ties are ranked by speed. Use the best model for the task type;",
    "a model under 0.5 for a task type should not get that type of task. Rerun the benchmark when `opencode models` changes.",
    "",
    "| Rank | Model | bugfix | tests | implement | mechanical | overall | median s |",
    "| --- | --- | --- | --- | --- | --- | --- | --- |",
]
for i, (o, m, per, s) in enumerate(rows, 1):
    lines.append(f"| {i} | `{m}` | " + " | ".join(cell(per[k]) for k in TASKS) + f" | {o:.2f} | {'-' if s is None else int(s)} |")
lines += ["", "## Best free model per task type", ""]
for k in TASKS:
    best = sorted(((per[k], o, m, s) for o, m, per, s in rows if per[k] is not None), key=lambda b: (-b[0], -b[1], b[3] if b[3] is not None else 1e9))[:2]
    if best and best[0][0] >= 0.5:
        lines.append(f"- **{k}**: `{best[0][2]}` ({best[0][0]:.2f})" + (f", then `{best[1][2]}` ({best[1][0]:.2f})" if len(best) > 1 and best[1][0] >= 0.5 else ""))
    else:
        lines.append(f"- **{k}**: no free model scores 0.5 or more: start at Haiku.")
if limited:
    lines += ["", "Rate-limited or unavailable during benchmarking (retry later): " + ", ".join(f"`{m}` ({n})" for m, n in limited.items())]
lines += ["", "Task types: bugfix = find and fix a bug with a failing test; tests = write tests that catch real bugs (mutants);",
          "implement = implement a function from a precise spec; mechanical = rename/refactor across files without breaking anything.", ""]
open(out, "w").write("\n".join(lines))
print("\n".join(lines))
