# Package-manager layer shared by provision.sh and backup.sh. Source it; do not run it.
#
# Sets PM (dnf|apt|pacman|zypper) and OS_ID via pm_detect. Package names in
# packages/core-apps.txt are Fedora names; pm_map translates them through
# packages/names.tsv. PROVISION_OS_RELEASE points detection at a fake
# os-release file (used to test other distros on this machine).

PM_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OS_RELEASE="${PROVISION_OS_RELEASE:-/etc/os-release}"
NAMES_TSV="${PROVISION_NAMES_TSV:-$PM_LIB_DIR/packages/names.tsv}"
PM=""
OS_ID=""

pm_detect() {
  local id="" like="" cand
  if [ -r "$OS_RELEASE" ]; then
    id="$(. "$OS_RELEASE"; echo "${ID:-}")"
    like="$(. "$OS_RELEASE"; echo "${ID_LIKE:-}")"
  fi
  OS_ID="$id"
  PM=""
  case " $id $like " in
    *" fedora "* | *" rhel "* | *" centos "*) PM=dnf ;;
    *" debian "* | *" ubuntu "*) PM=apt ;;
    *" arch "*) PM=pacman ;;
    *" suse "* | *" opensuse"*) PM=zypper ;;
  esac
  # Trust os-release only if the manager exists (skipped when faking it for a
  # test); otherwise fall back to whatever manager is on PATH.
  if [ -n "$PM" ] && [ -z "${PROVISION_OS_RELEASE:-}" ]; then
    command -v "$(pm_bin)" >/dev/null || PM=""
  fi
  if [ -z "$PM" ]; then
    for cand in dnf apt-get pacman zypper; do
      if command -v "$cand" >/dev/null; then
        PM="${cand/apt-get/apt}"
        break
      fi
    done
  fi
  [ -n "$PM" ]
}

pm_bin() { [ "$PM" = apt ] && echo apt-get || echo "$PM"; }

# Fedora name -> this distro's name; prints "-" when it has no package here.
# Names without a row in names.tsv are the same everywhere.
pm_map() {
  local col
  case "$PM" in
    apt) col=2 ;;
    pacman) col=3 ;;
    zypper) col=4 ;;
    *) printf '%s\n' "$1"; return 0 ;;
  esac
  awk -F'\t' -v n="$1" -v c="$col" '
    /^[[:space:]]*(#|$)/ { next }
    $1 == n { print $c; f = 1; exit }
    END { if (!f) print n }' "$NAMES_TSV" 2>/dev/null || printf '%s\n' "$1"
}

# Refresh package metadata (needs root).
pm_refresh_argv() {
  case "$PM" in
    dnf) echo "dnf makecache" ;;
    apt) echo "apt-get update" ;;
    pacman) echo "pacman -Sy" ;;
    zypper) echo "zypper -n refresh" ;;
  esac
}

# Install command prefix (needs root); append package names.
pm_install_argv() {
  case "$PM" in
    dnf) echo "dnf install -y" ;;
    apt) echo "apt-get install -y" ;;
    pacman) echo "pacman -S --needed --noconfirm" ;;
    zypper) echo "zypper -n install" ;;
  esac
}

# Print the subset of the given (already mapped) names that a configured repo
# offers. One query for the whole list where the manager allows it.
pm_available() {
  local n tmp
  case "$PM" in
    dnf)
      dnf repoquery --available --qf '%{name}\n' "$@" 2>/dev/null | sort -u
      ;;
    pacman)
      tmp="$(pacman -Slq 2>/dev/null | sort -u)"
      for n in "$@"; do grep -qxF "$n" <<<"$tmp" && printf '%s\n' "$n"; done
      ;;
    apt)
      for n in "$@"; do
        apt-cache policy "$n" 2>/dev/null | grep -qE '^\s+Candidate: [^(]' && printf '%s\n' "$n"
      done
      ;;
    zypper)
      for n in "$@"; do
        zypper -n --no-refresh search -x -t package "$n" >/dev/null 2>&1 && printf '%s\n' "$n"
      done
      ;;
  esac
  return 0
}

# Installed version of one package, empty if absent.
pm_installed_version() {
  case "$PM" in
    dnf | zypper) rpm -q --qf '%{version}' "$1" 2>/dev/null | grep -v 'not installed' ;;
    apt) dpkg-query -W -f='${Version}' "$1" 2>/dev/null ;;
    pacman) pacman -Q "$1" 2>/dev/null | awk '{print $2}' ;;
  esac
  return 0
}
