# Profile: default

- Split tasks by module or directory. No file is owned by two tasks.
- Hot files the orchestrator owns: dependency manifests and lockfiles, entry points and wiring, shared types and config.
- Setup in a new worktree: whatever the scout found (dependency install).
- Checks: the build, test, lint and type-check commands the scout found. If none exist, the orchestrator decides minimal checks (for example running the program on a sample input).
- Reviewer focus: correctness, error handling, edge cases, security, edits outside `owns`.
