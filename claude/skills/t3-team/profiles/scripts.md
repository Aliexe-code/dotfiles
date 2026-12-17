# Profile: scripts and infrastructure (shell, systemd, dotfiles, CI config)

- Do NOT parallelize writers: one implementer for the whole change, then QA and review. Scouts may still run in parallel.
- The orchestrator does high-stakes work itself: anything with sudo, systemd units, firewall, users and permissions, package install/removal, disks, deleting data.
- Workers never run sudo, never restart services, never install or remove packages: they list such commands in their report instead.
- Checks: `bash -n` / `zsh -n` on changed scripts, `shellcheck` if installed, the tool's own config check when it exists (`systemd-analyze verify`, `nginx -t`, `sshd -t`), and a dry run where the script supports one.
- Reviewer focus: quoting and word splitting, `set -euo pipefail` where appropriate, error handling, idempotency, destructive commands, hard-coded paths, secrets in files.
