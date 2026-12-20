#!/bin/sh
# claude-termux uninstaller. Removes the launcher and state file.
# Removes the Debian rootfs ONLY after you type "yes" (it also deletes everything
# else you stored inside that Debian, including Claude Code login/config).
# Also removes the Termux packages the installer added: gum (and dialog, from 0.6.x) always, proot-distro
# only after Debian is gone and you type "yes".
set -eu

PREFIX="${PREFIX:-}"
DISTRO="debian"
PD_BASE="${PD_BASE:-$PREFIX/var/lib/proot-distro}"

# Is the distro installed? Ask proot-distro first (newer versions list containers
# with `list -q`), then fall back to the on-disk layouts: containers/<n>/rootfs
# (newer) and installed-rootfs/<n> (older/legacy). Requires /etc/os-release so an
# empty or interrupted directory does not count as installed.
distro_installed() {
  if names=$(proot-distro list -q 2>/dev/null) && [ -n "$names" ]; then
    if printf '%s\n' "$names" | grep -qx "$DISTRO"; then
      return 0
    fi
  fi
  [ -e "$PD_BASE/containers/$DISTRO/rootfs/etc/os-release" ] ||
    [ -e "$PD_BASE/installed-rootfs/$DISTRO/etc/os-release" ]
}
LAUNCHER="$PREFIX/bin/claude"
CONF="$PREFIX/etc/claude-termux.conf"

case "$PREFIX" in
  *com.termux*) ;;
  *)
    printf 'error: run this inside Termux.\n' >&2
    exit 1
    ;;
esac

if [ -e "$LAUNCHER" ]; then
  if grep -q 'claude-termux launcher' "$LAUNCHER" 2>/dev/null; then
    rm -f "$LAUNCHER"
    printf 'Removed %s\n' "$LAUNCHER"
    if [ -e "$LAUNCHER.bak" ]; then
      mv "$LAUNCHER.bak" "$LAUNCHER"
      printf 'Restored previous %s from backup\n' "$LAUNCHER"
    fi
  else
    printf 'Skipping %s: not created by claude-termux\n' "$LAUNCHER"
  fi
else
  printf 'No launcher at %s\n' "$LAUNCHER"
fi

for tool in claude-here claude-termux; do
  dest="$PREFIX/bin/$tool"
  if [ -e "$dest" ] && grep -q 'claude-termux launcher' "$dest" 2>/dev/null; then
    rm -f "$dest"
    printf 'Removed %s\n' "$dest"
  fi
done
# Termux colours written by `claude-termux style theme` (only if still ours).
COLORS="${TERMUX_DIR:-${HOME:-}/.termux}/colors.properties"
if [ -f "$COLORS" ] && grep -q '^# claude-termux style: ' "$COLORS" 2>/dev/null; then
  rm -f "$COLORS"
  printf 'Removed %s\n' "$COLORS"
  if [ -e "$COLORS.claude-termux.bak" ]; then
    mv "$COLORS.claude-termux.bak" "$COLORS"
    printf 'Restored your previous colours\n'
  fi
fi
# This script may be running from the copy in $SHARE; sh keeps its open file, so removing it is safe.
rm -rf "$PREFIX/share/claude-termux"

if [ -e "$CONF" ]; then
  rm -f "$CONF"
  printf 'Removed %s\n' "$CONF"
fi

REMOVE_PD=0
if command -v proot-distro >/dev/null 2>&1 && distro_installed; then
  printf '\nThe Debian container "%s" still exists.\n' "$DISTRO"
  printf 'Removing it deletes EVERYTHING inside it (Claude Code, its login, any files you kept there).\n'
  printf 'Type "yes" to remove it, anything else to keep it: '
  answer=""
  # -r is not enough: /dev/tty can be readable yet unopenable (no controlling tty).
  if (: </dev/tty) 2>/dev/null; then
    read -r answer </dev/tty || answer=""
  else
    read -r answer || answer=""
  fi
  if [ "$answer" = "yes" ]; then
    proot-distro remove "$DISTRO"
    printf 'Removed Debian.\n'
    REMOVE_PD=1
  else
    printf 'Kept Debian. Remove later with: proot-distro remove %s\n' "$DISTRO"
  fi
else
  printf 'No Debian container found.\n'
  REMOVE_PD=1
fi

if [ "$REMOVE_PD" = 1 ] && command -v proot-distro >/dev/null 2>&1; then
  printf '\nproot-distro is no longer needed by claude-termux. If you use it for other distros, keep it.\n'
  printf 'Type "yes" to remove the proot-distro package, anything else to keep it: '
  answer=""
  if (: </dev/tty) 2>/dev/null; then
    read -r answer </dev/tty || answer=""
  else
    read -r answer || answer=""
  fi
  if [ "$answer" = "yes" ]; then
    pkg uninstall -y proot-distro || printf 'Could not remove proot-distro. Run: pkg uninstall proot-distro\n'
  else
    printf 'Kept proot-distro. Remove later with: pkg uninstall proot-distro\n'
  fi
fi

for p in gum dialog; do
  if command -v "$p" >/dev/null 2>&1; then
    pkg uninstall -y "$p" || printf 'Could not remove %s. Run: pkg uninstall %s\n' "$p" "$p"
  fi
done
