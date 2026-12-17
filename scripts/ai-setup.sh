#!/usr/bin/env bash
# Set up the AI coding stack on any distro: Claude Code, OpenCode, Codex, T3 Code
# (CLI, background service, desktop app) and the delegation setup in t3/ + claude/.
# Runs after deploy.sh (which links the skills, CLAUDE.md, t3.zsh, team.ts, ...).
# Idempotent; no sudo; every installer is the tool's official per-user one.
#
#   ./scripts/ai-setup.sh             # everything
#   ./scripts/ai-setup.sh --dry-run   # show what would happen
#   ./scripts/ai-setup.sh --only clis,t3,desktop,claude
set -uo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DRY_RUN=0
ONLY=""
STEPS="clis t3 desktop claude"

while [ $# -gt 0 ]; do
  case "$1" in
    -n | --dry-run) DRY_RUN=1 ;;
    --only) ONLY="${2:-}"; shift ;;
    *) echo "usage: $0 [--dry-run] [--only $(echo $STEPS | tr ' ' ',')]" >&2; exit 2 ;;
  esac
  shift
done

c_blue=$'\033[0;34m'; c_grn=$'\033[0;32m'; c_yel=$'\033[1;33m'; c_off=$'\033[0m'
if [ ! -t 1 ]; then c_blue=""; c_grn=""; c_yel=""; c_off=""; fi
step() { echo "${c_blue}==> $*${c_off}"; }
note() { echo "${c_yel}    ! $*${c_off}"; }
ok() { echo "${c_grn}    ✓ $*${c_off}"; }
run() {
  if [ "$DRY_RUN" -eq 1 ]; then echo "    (dry) $*"; return 0; fi
  "$@"
}
wanted() { [ -z "$ONLY" ] || case ",$ONLY," in *",$1,"*) return 0 ;; *) return 1 ;; esac; }

# The official installers put binaries here; make them visible to this script.
export PATH="$HOME/.local/bin:$HOME/.opencode/bin:$HOME/.claude/local:$PATH"

have_python() {
  command -v python3 >/dev/null && return 0
  note "python3 is missing: settings were not merged. Install python3 and rerun ./scripts/ai-setup.sh"
  return 1
}

step_clis() {
  step "AI CLIs (official per-user installers)"
  local name url shell
  while read -r name url shell; do
    if command -v "$name" >/dev/null; then
      ok "$name present ($(command -v "$name"))"
    elif [ "$DRY_RUN" -eq 1 ]; then
      echo "    (dry) curl -fsSL $url | $shell"
    else
      echo "    installing $name from $url"
      curl -fsSL "$url" | "$shell" || note "$name install failed; rerun later: curl -fsSL $url | $shell"
    fi
  done <<'EOF'
claude https://claude.ai/install.sh bash
opencode https://opencode.ai/install bash
codex https://chatgpt.com/codex/install.sh sh
t3 https://t3.codes/install.sh sh
EOF
  echo "    Sign in once per machine: claude, opencode auth login, codex login"
}

step_t3() {
  step "T3 Code settings + background service"
  local settings="$HOME/.t3/userdata/settings.json" codex_bin before changed=0
  codex_bin="$(command -v codex 2>/dev/null || true)"
  if have_python; then
    if [ "$DRY_RUN" -eq 1 ]; then
      echo "    (dry) merge t3/settings.json into $settings (codex binaryPath=${codex_bin:-none})"
    else
      mkdir -p "$(dirname "$settings")"
      [ -f "$settings" ] && cp "$settings" "$settings.bak"
      before="$(cat "$settings" 2>/dev/null)"
      python3 -I - "$DOTFILES_DIR/t3/settings.json" "$settings" "$codex_bin" <<'PY'
import json, os, sys
src, dst, codex = sys.argv[1:4]
want = json.load(open(src))
have = json.load(open(dst)) if os.path.exists(dst) else {}
def merge(a, b):  # the repo's keys win; keys only the machine has are kept
    for k, v in b.items():
        a[k] = merge(a.get(k, {}), v) if isinstance(v, dict) and isinstance(a.get(k), dict) else v
    return a
merge(have, want)
if codex:  # the service's PATH may not include ~/.local/bin, so point at codex directly
    have["providerInstances"]["codex"].setdefault("config", {})["binaryPath"] = codex
json.dump(have, open(dst, "w"), indent=2)
PY
      if [ "$before" = "$(cat "$settings")" ]; then ok "$settings already up to date"; else changed=1; ok "merged into $settings"; fi
    fi
  fi
  if ! command -v t3 >/dev/null; then
    note "t3 not installed; run the clis step first"
    return 0
  fi
  if t3 service status 2>/dev/null | grep -q 'Status: installed'; then
    ok "t3 background service installed"
    # Restart only when settings changed: a restart interrupts running threads.
    [ "$changed" -eq 1 ] && { run t3 service restart >/dev/null 2>&1 || true; ok "service restarted to load the new settings"; }
  else
    run t3 service install || note "t3 service install failed (needs systemd --user)"
  fi
}

step_desktop() {
  step "T3 Code desktop app (AppImage, own T3CODE_HOME, paired to the service)"
  local app="$HOME/Applications/T3-Code-x86_64.AppImage" desk="$HOME/.local/share/applications/t3code.desktop"
  if [ "$(uname -m)" != "x86_64" ]; then
    note "no AppImage for $(uname -m); use the CLI or 't3 app'"
    return 0
  fi
  if [ -x "$app" ]; then
    ok "AppImage present"
  elif [ "$DRY_RUN" -eq 1 ]; then
    echo "    (dry) download the latest x86_64 AppImage from github.com/pingdotgg/t3code, verify sha512"
  else
    local api url yml want got tmp
    tmp="$(mktemp -d)"
    api="$(curl -fsSL https://api.github.com/repos/pingdotgg/t3code/releases/latest)" || { note "GitHub API unreachable"; return 0; }
    url="$(printf '%s' "$api" | grep -oE '"browser_download_url": *"[^"]*x86_64\.AppImage"' | head -1 | sed 's/.*"\(http[^"]*\)"/\1/')"
    yml="$(printf '%s' "$api" | grep -oE '"browser_download_url": *"[^"]*latest-linux\.yml"' | head -1 | sed 's/.*"\(http[^"]*\)"/\1/')"
    [ -n "$url" ] || { note "no x86_64 AppImage in the latest release"; return 0; }
    curl -fL --progress-bar -o "$tmp/app" "$url" || { note "download failed"; return 0; }
    if [ -n "$yml" ] && curl -fsSL -o "$tmp/latest.yml" "$yml"; then
      want="$(grep -A2 -F "$(basename "$url")" "$tmp/latest.yml" | grep -m1 -oE 'sha512: *[A-Za-z0-9+/=]+' | awk '{print $2}')"
      got="$(openssl dgst -sha512 -binary "$tmp/app" | base64 -w0)"
      if [ -n "$want" ] && [ "$want" != "$got" ]; then
        note "sha512 mismatch: not installing the AppImage"; rm -rf "$tmp"; return 0
      fi
      [ -n "$want" ] && ok "sha512 verified"
    fi
    mkdir -p "$(dirname "$app")"
    install -m 755 "$tmp/app" "$app"
    rm -rf "$tmp"
    ok "installed $app"
  fi
  if [ "$DRY_RUN" -eq 0 ]; then
    mkdir -p "$(dirname "$desk")" "$HOME/.t3-desktop"
    cat >"$desk" <<EOF
[Desktop Entry]
Name=T3 Code
Comment=T3 Code desktop app (paired to the t3 background service)
Exec=env T3CODE_HOME=$HOME/.t3-desktop $app %U
Terminal=false
Type=Application
Categories=Development;
MimeType=x-scheme-handler/t3code;
EOF
    command -v update-desktop-database >/dev/null && update-desktop-database "$(dirname "$desk")" 2>/dev/null
    ok "desktop entry $desk"
  fi
  echo "    First launch only: run 't3 pair --base-dir ~/.t3' and open the link it prints in the app."
}

step_claude() {
  step "Claude Code settings (base keys; your own values are kept)"
  local settings="$HOME/.claude/settings.json"
  have_python || return 0
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "    (dry) merge claude/settings.base.json into $settings"
    return 0
  fi
  mkdir -p "$(dirname "$settings")"
  [ -f "$settings" ] && cp "$settings" "$settings.bak"
  python3 -I - "$DOTFILES_DIR/claude/settings.base.json" "$settings" <<'PY'
import json, os, sys
src, dst = sys.argv[1:3]
base = json.load(open(src))
have = json.load(open(dst)) if os.path.exists(dst) else {}
def merge(a, b):  # fill in what is missing; lists gain missing items; never overwrite
    for k, v in b.items():
        if k not in a:
            a[k] = v
        elif isinstance(v, dict) and isinstance(a[k], dict):
            merge(a[k], v)
        elif isinstance(v, list) and isinstance(a[k], list):
            a[k] += [x for x in v if json.dumps(x, sort_keys=True) not in {json.dumps(y, sort_keys=True) for y in a[k]}]
    return a
hooks = base.pop("hooks", {})
merge(have, base)
text = json.dumps(have.get("hooks", {}))
for event, groups in hooks.items():
    for g in groups:
        if all(h["command"] not in text for h in g["hooks"]):
            have.setdefault("hooks", {}).setdefault(event, []).append(g)
json.dump(have, open(dst, "w"), indent=2)
PY
  ok "merged into $settings"
}

for s in $STEPS; do
  wanted "$s" && "step_$s"
done
step "AI setup done"
