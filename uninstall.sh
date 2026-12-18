#!/bin/sh
# claude-termux uninstaller. Removes the launcher and state file.
# Removes the Debian rootfs ONLY after you type "yes" (it also deletes everything
# else you stored inside that Debian, including Claude Code login/config).
# proot-distro itself is left installed.
set -eu

PREFIX="${PREFIX:-}"
DISTRO="debian"
ROOTFS="${PD_ROOTFS:-$PREFIX/var/lib/proot-distro/installed-rootfs/$DISTRO}"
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

if [ -e "$CONF" ]; then
  rm -f "$CONF"
  printf 'Removed %s\n' "$CONF"
fi

if [ -d "$ROOTFS" ]; then
  printf '\nThe Debian rootfs at %s still exists.\n' "$ROOTFS"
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
  else
    printf 'Kept Debian. Remove later with: proot-distro remove %s\n' "$DISTRO"
  fi
else
  printf 'No Debian rootfs found; nothing else to remove.\n'
fi
