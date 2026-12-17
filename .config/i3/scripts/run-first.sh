#!/usr/bin/env bash
# Run the first executable among the given candidate paths; do nothing if none
# exists. Helper daemons (polkit agent, xapp tray bridge, xdg-desktop-portal)
# live in /usr/libexec on Fedora, /usr/lib/<multiarch> on Debian/Ubuntu and
# /usr/lib on Arch, so the i3 config lists every location instead of one.
for p in "$@"; do
  if [ -x "$p" ]; then
    exec "$p"
  fi
done
exit 0
