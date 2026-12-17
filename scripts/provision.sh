#!/usr/bin/env bash
# Provision a fresh machine from this repo: Fedora, Debian/Ubuntu, Arch, openSUSE.
# Replaces the old install.sh, which hard-exited unless pacman existed.
#
#   ./scripts/provision.sh                 # every step
#   ./scripts/provision.sh --dry-run       # show what would run
#   ./scripts/provision.sh --only fonts    # subset (comma-separated)
#
# Steps: i3check repos packages flatpak tools fonts zsh ohmyzsh deploy ai
set -uo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DRY_RUN=0
ONLY=""
STEPS="i3check repos packages flatpak tools fonts zsh ohmyzsh deploy ai"

usage() {
  echo "usage: $0 [--dry-run] [--only $(echo $STEPS | tr ' ' ',')]" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    -n | --dry-run) DRY_RUN=1 ;;
    --only)
      [ $# -ge 2 ] || usage
      ONLY="$2"
      shift
      ;;
    -h | --help) usage ;;
    *) usage ;;
  esac
  shift
done

c_blue=$'\033[0;34m'; c_grn=$'\033[0;32m'; c_yel=$'\033[1;33m'; c_red=$'\033[0;31m'; c_off=$'\033[0m'
if [ ! -t 1 ]; then c_blue=""; c_grn=""; c_yel=""; c_red=""; c_off=""; fi

# Progress chatter goes to stderr: filter_installable() prints package names on
# stdout and gets captured, so a note() there would end up inside the dnf args.
step() { echo "${c_blue}==> $*${c_off}" >&2; }
note() { echo "${c_yel}    ! $*${c_off}" >&2; }
ok() { echo "${c_grn}    ✓ $*${c_off}" >&2; }
die() { echo "${c_red}ERROR: $*${c_off}" >&2; exit 1; }

wanted() {
  case ",${ONLY}," in
    '' | ',,') return 0 ;;
  esac
  case ",$ONLY," in
    *",$1,"*) return 0 ;;
    *) return 1 ;;
  esac
}

run() {
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "    (dry) $*"
    return 0
  fi
  "$@"
}

# shellcheck source=scripts/pm-lib.sh
. "$DOTFILES_DIR/scripts/pm-lib.sh"

# Map each Fedora name to this distro's name (packages/names.tsv), then ask the
# package manager what is available: a package that moved to COPR, has no
# equivalent here, or is a typo degrades to a warning instead of aborting.
filter_installable() {
  local file="$1" n m
  local mapped=()
  while read -r n; do
    m="$(pm_map "$n")"
    if [ "$m" = "-" ]; then
      note "skipping '$n': no package for $PM (see packages/names.tsv)"
    else
      mapped+=("$m")
    fi
  done < <(grep -vE '^\s*(#|$)' "$file")
  pm_available "${mapped[@]}" >"$tmp_dir/available"
  for m in "${mapped[@]}"; do
    if grep -qxF "$m" "$tmp_dir/available"; then
      printf '%s\n' "$m"
    else
      note "skipping '$m': not in any enabled $PM repo"
    fi
  done
}

step_i3check() {
  step "Checking what this config expects from the OS"
  local v
  v="$(pm_installed_version "$(pm_map i3)")"
  if [ -n "$v" ]; then
    ok "i3 $v present"
  else
    note "i3 absent; core-apps.txt pulls it (on Fedora the i3 spin is the intended base)"
  fi
  if systemctl is-enabled lightdm >/dev/null 2>&1; then
    ok "lightdm enabled — this session is X11 (the old Arch setup used ly)"
  else
    note "lightdm is not enabled; these configs need an X11 session"
  fi
  if [ -z "$ONLY" ]; then
    echo "    ${c_yel}!${c_off} Browser profiles are not provisioned by design:"
    echo "      LibreWolf ~/.config/librewolf"
    echo "      Re-sign in, or use each browser's own sync."
  fi
}

# VSCodium repo, per package manager. dnf and zypper take the .repo file in
# packages/third-party; apt needs the signing key plus a sources entry.
repos_vscodium() {
  local f="$DOTFILES_DIR/packages/third-party/vscodium.repo" repoid
  repoid="$(grep -m1 -oE '^\[[^]]+\]' "$f" 2>/dev/null | tr -d '[]')"
  case "$PM" in
    dnf)
      [ -n "$repoid" ] || { note "$f has no [section] header; skipping"; return; }
      if dnf repolist -q "$repoid" >/dev/null 2>&1; then
        ok "$repoid already enabled"
      else
        echo "    copying repo definition for $repoid (sudo)" >&2
        run sudo cp "$f" "/etc/yum.repos.d/$repoid.repo"
      fi
      ;;
    zypper)
      [ -n "$repoid" ] || { note "$f has no [section] header; skipping"; return; }
      if [ -e "/etc/zypp/repos.d/$repoid.repo" ]; then
        ok "$repoid already enabled"
      else
        echo "    copying repo definition for $repoid (sudo)" >&2
        run sudo cp "$f" "/etc/zypp/repos.d/$repoid.repo"
        run sudo zypper -n --gpg-auto-import-keys refresh "$repoid"
      fi
      ;;
    apt)
      if [ -e /etc/apt/sources.list.d/vscodium.list ]; then
        ok "vscodium apt source already present"
      elif ! command -v gpg >/dev/null && [ "$DRY_RUN" -eq 0 ]; then
        note "gpg missing; install gnupg, then rerun for the VSCodium repo"
      else
        echo "    adding VSCodium apt repo and signing key (sudo)" >&2
        run sudo mkdir -p /usr/share/keyrings
        run bash -c 'curl -fsSL https://gitlab.com/paulcarroty/vscodium-deb-rpm-repo/-/raw/master/pub.gpg | gpg --dearmor | sudo tee /usr/share/keyrings/vscodium-archive-keyring.gpg >/dev/null'
        run bash -c 'echo "deb [arch=amd64,arm64 signed-by=/usr/share/keyrings/vscodium-archive-keyring.gpg] https://download.vscodium.com/debs vscodium main" | sudo tee /etc/apt/sources.list.d/vscodium.list >/dev/null'
        run sudo apt-get update
      fi
      ;;
    pacman)
      note "codium is AUR-only on Arch (e.g. vscodium-bin); skipping it"
      ;;
  esac
}

# Ghostty: Fedora COPR, Arch's extra repo; no distro package elsewhere.
repos_ghostty() {
  case "$PM:$OS_ID" in
    dnf:fedora)
      if compgen -G "/etc/yum.repos.d/*scottames*ghostty*.repo" >/dev/null; then
        ok "COPR scottames/ghostty already enabled"
      else
        echo "    enabling COPR scottames/ghostty (sudo)" >&2
        run sudo dnf copr enable -y scottames/ghostty
      fi
      ;;
    pacman:*) ok "ghostty comes from Arch's extra repo" ;;
    *) note "no ghostty package for $OS_ID/$PM; build it from ghostty.org or use another terminal" ;;
  esac
}

# LibreWolf: its rpm repo works for dnf and zypper; elsewhere the flatpak step
# installs io.gitlab.librewolf-community (bin/browser runs whichever exists).
repos_librewolf() {
  local f="$DOTFILES_DIR/packages/third-party/librewolf.repo" dir
  case "$PM" in
    dnf) dir=/etc/yum.repos.d ;;
    zypper) dir=/etc/zypp/repos.d ;;
    *) ok "LibreWolf comes from flatpak on $PM"; return ;;
  esac
  if [ -e "$dir/librewolf.repo" ]; then
    ok "librewolf repo already enabled"
  else
    echo "    copying repo definition for librewolf (sudo)" >&2
    run sudo cp "$f" "$dir/librewolf.repo"
  fi
}

step_repos() {
  step "Third-party repos for $PM (VSCodium, ghostty, LibreWolf)"
  repos_vscodium
  repos_ghostty
  repos_librewolf
}

step_packages() {
  step "Installing curated packages (packages/core-apps.txt) with $PM"
  local list total
  # shellcheck disable=SC2046
  run sudo $(pm_refresh_argv) || note "repo refresh failed; continuing with cached metadata"
  list="$(filter_installable "$DOTFILES_DIR/packages/core-apps.txt")"
  [ -n "$list" ] || die "no installable packages resolved from core-apps.txt"
  total="$(grep -cvE '^\s*(#|$)' "$DOTFILES_DIR/packages/core-apps.txt")"
  echo "    $(printf '%s\n' "$list" | wc -l) of $total names available; installing (sudo)"
  # shellcheck disable=SC2086,SC2046
  run sudo $(pm_install_argv) $list || note "some packages failed; continuing"
}

step_flatpak() {
  step "Installing flatpak apps (packages/flatpak.txt)"
  if ! command -v flatpak >/dev/null; then
    note "flatpak missing; installing it"
    # shellcheck disable=SC2046
    run sudo $(pm_install_argv) flatpak
  fi
  run flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  if ! command -v librewolf >/dev/null && ! flatpak list --app 2>/dev/null | grep -q io.gitlab.librewolf-community; then
    run flatpak install -y --noninteractive flathub io.gitlab.librewolf-community
  fi
  local app
  while read -r app; do
    if flatpak list --app 2>/dev/null | grep -qxF "$app"; then
      ok "$app already installed"
    else
      run flatpak install -y --noninteractive flathub "$app"
    fi
  done < <(grep -vE '^\s*(#|$)' "$DOTFILES_DIR/packages/flatpak.txt")
}

# ---- tools: no sudo, everything lands in ~/.local -------------------------
# Not in the distro repos (or too old there), so they come from upstream
# release tarballs. GitHub's /releases/latest/download/ URL always follows the
# newest release, so no version is pinned here.
BIN_DIR="$HOME/.local/bin"
OPT_DIR="$HOME/.local/opt"
NVIM_MIN="0.12"

# true if $1 >= $2 (dotted numeric versions)
ver_ge() { [ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -n1)" = "$2" ]; }

nvim_version() { "$1" --version 2>/dev/null | sed -n '1s/^NVIM v\([0-9.]*\).*/\1/p'; }

# fetch_extract URL DEST_DIR [tar args...]
fetch_extract() {
  local url="$1" dest="$2"
  shift 2
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "    (dry) curl -fsSL $url | tar -xz -C $dest $*"
    return 0
  fi
  mkdir -p "$dest"
  curl -fsSL "$url" | tar -xz -C "$dest" "$@"
}

tools_arch() {
  case "$(uname -m)" in
    x86_64 | amd64) ARCH_GNU=x86_64; ARCH_NV=x86_64; ARCH_LG=x86_64 ;;
    aarch64 | arm64) ARCH_GNU=aarch64; ARCH_NV=arm64; ARCH_LG=arm64 ;;
    *) return 1 ;;
  esac
}

tool_zellij() {
  if command -v zellij >/dev/null; then
    ok "zellij present ($(command -v zellij))"
    return
  fi
  run mkdir -p "$BIN_DIR"
  fetch_extract "https://github.com/zellij-org/zellij/releases/latest/download/zellij-${ARCH_GNU}-unknown-linux-musl.tar.gz" "$BIN_DIR" zellij
}

tool_lazygit() {
  if command -v lazygit >/dev/null; then
    ok "lazygit present ($(command -v lazygit))"
    return
  fi
  run mkdir -p "$BIN_DIR"
  # Asset names embed the version, so resolve the latest tag from the redirect.
  local tag="" ver="<latest>"
  if [ "$DRY_RUN" -eq 0 ]; then
    tag="$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/jesseduffield/lazygit/releases/latest)"
    ver="${tag##*/v}"
    case "$ver" in '' | */*) note "could not resolve the latest lazygit release"; return ;; esac
  fi
  fetch_extract "https://github.com/jesseduffield/lazygit/releases/download/v${ver}/lazygit_${ver}_Linux_${ARCH_LG}.tar.gz" "$BIN_DIR" lazygit
}

tool_nvim() {
  local have="" v
  if [ -x "$OPT_DIR/nvim/bin/nvim" ]; then
    v="$(nvim_version "$OPT_DIR/nvim/bin/nvim")"
    [ -n "$v" ] && ver_ge "$v" "$NVIM_MIN" && have="$v (~/.local/opt/nvim)"
  fi
  if [ -z "$have" ] && command -v nvim >/dev/null; then
    v="$(nvim_version "$(command -v nvim)")"
    [ -n "$v" ] && ver_ge "$v" "$NVIM_MIN" && have="$v ($(command -v nvim))"
  fi
  if [ -n "$have" ]; then
    ok "neovim $have is >= $NVIM_MIN"
    return
  fi
  note "neovim missing or older than $NVIM_MIN (vim.pack needs it); installing the upstream release"
  run mkdir -p "$BIN_DIR" "$OPT_DIR/nvim"
  fetch_extract "https://github.com/neovim/neovim/releases/latest/download/nvim-linux-${ARCH_NV}.tar.gz" "$OPT_DIR/nvim" --strip-components=1
  run ln -sfn "$OPT_DIR/nvim/bin/nvim" "$BIN_DIR/nvim"
}

step_tools() {
  step "User-local tools: zellij, lazygit, neovim >= $NVIM_MIN (-> ~/.local, no sudo)"
  command -v curl >/dev/null || { note "curl missing; install it and rerun this step"; return; }
  command -v tar >/dev/null || { note "tar missing; install it and rerun this step"; return; }
  tools_arch || { note "unsupported architecture $(uname -m); skipping tools"; return; }
  tool_zellij
  tool_lazygit
  tool_nvim
  case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *) note "$BIN_DIR is not on PATH in this shell; home/.zshrc adds it for new sessions" ;;
  esac
}

step_fonts() {
  step "JetBrainsMono Nerd Font (required by polybar, rofi, ghostty, xsettingsd)"
  run "$DOTFILES_DIR/scripts/install-fonts.sh"
}

step_zsh() {
  step "Default shell"
  local target="" cand
  for cand in /bin/zsh /usr/bin/zsh; do
    if grep -qxF "$cand" /etc/shells; then
      target="$cand"
      break
    fi
  done
  [ -n "$target" ] || die "no zsh entry in /etc/shells; run the packages step first"
  if [ "$(getent passwd "$USER" | cut -d: -f7)" = "$target" ]; then
    ok "login shell is already $target"
  else
    run chsh -s "$target" "$USER"
  fi
}

step_ohmyzsh() {
  step "oh-my-zsh + plugins (home/.zshrc expects these exact paths)"
  if [ -d "$HOME/.oh-my-zsh" ]; then
    ok "~/.oh-my-zsh present"
  else
    run git clone --depth=1 https://github.com/ohmyzsh/ohmyzsh.git "$HOME/.oh-my-zsh"
  fi
  local p
  for p in zsh-autosuggestions zsh-syntax-highlighting; do
    if [ -d "$HOME/.oh-my-zsh/custom/plugins/$p" ]; then
      ok "plugin $p present"
    else
      run git clone --depth=1 "https://github.com/zsh-users/$p.git" "$HOME/.oh-my-zsh/custom/plugins/$p"
    fi
  done
}

step_deploy() {
  step "Deploying config into place"
  run "$DOTFILES_DIR/scripts/deploy.sh"
}

step_ai() {
  step "AI tooling (scripts/ai-setup.sh)"
  local s="$DOTFILES_DIR/scripts/ai-setup.sh"
  if [ -x "$s" ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
      "$s" --dry-run
    else
      "$s"
    fi
  else
    note "scripts/ai-setup.sh not present or not executable; skipping"
  fi
}

# ---------------------------------------------------------------------
pm_detect ||
  die "no supported package manager (dnf, apt, pacman, zypper). The configs in this repo are still yours on any distro."

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

os_name="$(. "$OS_RELEASE" 2>/dev/null; echo "${PRETTY_NAME:-${NAME:-unknown}}")"
echo "${c_blue}==========================================================${c_off}"
echo "${c_blue}    ${os_name} ($PM) + i3 dotfiles provisioning${c_off}"
echo "${c_blue}==========================================================${c_off}"
if [ "$DRY_RUN" -eq 1 ]; then
  note "dry run: nothing will be executed"
fi

for s in $STEPS; do
  if wanted "$s"; then
    "step_$s"
  fi
done

step "Done"
echo "    Deliberately not provisioned (personal toolchains):"
echo "      lazydocker -> go install github.com/jesseduffield/lazydocker@latest; systemctl --user enable --now podman.socket"
echo "      V, Zig, bun, Node -> each upstream's own installer"
