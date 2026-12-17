# Free model scoreboard

Updated 2026-12-17 from the local benchmark (`~/.local/share/freebench/bench.sh`) and live delegation results.
Scores are 0-1 per task type (1 = always passed the hidden checks); ties are ranked by speed. Use the best model for the task type;
a model under 0.5 for a task type should not get that type of task. Rerun the benchmark when `opencode models` changes.

| Rank | Model | bugfix | tests | implement | mechanical | overall | median s |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | `opencode/muse-ember-1.1-free` | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 19 |
| 2 | `opencode/deepseek-v4.1-flash-free` | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 20 |
| 3 | `opencode/mimo-v2.6-flash-free` | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 37 |
| 4 | `opencode/hy4-flash-free` | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 39 |
| 5 | `opencode/subq-savant-1.4-free` | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 46 |
| 6 | `opencode/big-pickle` | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 46 |
| 7 | `opencode/nemotron-3.5-super-vl-free` | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 58 |
| 8 | `opencode/flint-v1.1-free` | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 62 |
| 9 | `opencode/iceman-free` | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 76 |
| 10 | `opencode/nemotron-3.5-lightning-free` | 1.00 | 1.00 | 0.00 | 1.00 | 0.75 | 43 |

## Best free model per task type

- **bugfix**: `opencode/muse-ember-1.1-free` (1.00), then `opencode/deepseek-v4.1-flash-free` (1.00)
- **tests**: `opencode/muse-ember-1.1-free` (1.00), then `opencode/deepseek-v4.1-flash-free` (1.00)
- **implement**: `opencode/muse-ember-1.1-free` (1.00), then `opencode/deepseek-v4.1-flash-free` (1.00)
- **mechanical**: `opencode/muse-ember-1.1-free` (1.00), then `opencode/deepseek-v4.1-flash-free` (1.00)

Rate-limited or unavailable during benchmarking (retry later): `opencode/tidepool-alpha-free` (4)

Task types: bugfix = find and fix a bug with a failing test; tests = write tests that catch real bugs (mutants);
implement = implement a function from a precise spec; mechanical = rename/refactor across files without breaking anything.
