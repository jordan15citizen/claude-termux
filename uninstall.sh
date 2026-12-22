#!/bin/sh
# claude-termux uninstaller. Removes the launcher and state file.
# Removes the Debian rootfs ONLY after you type "yes" (it also deletes everything
# else you stored inside that Debian, including Claude Code login/config).
# Also removes the Termux packages the installer added: gum and dialog (menus
# of older versions) always, proot-distro only after Debian is gone and you type "yes".
set -eu

PREFIX="${PREFIX:-}"
DISTRO="debian"
PD_BASE="${PD_BASE:-$PREFIX/var/lib/proot-distro}"

UI_COLS="" UI_CLR=""
if [ -t 1 ]; then
  { UI_COLS=$(stty size <&3 2>/dev/null); } 3>&1
  UI_COLS=${UI_COLS#* }
  [ "${UI_COLS:-0}" -gt 0 ] || UI_COLS=80
  UI_CLR=$(printf '\r\033[J')
fi
# Colour only on a terminal, and never when NO_COLOR is set (https://no-color.org).
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  C_ACC=$(printf '\033[38;5;173m') C_DIM=$(printf '\033[90m') C_BOLD=$(printf '\033[1m') C_OFF=$(printf '\033[0m')
  C_OK=$(printf '\033[32m') C_WARN=$(printf '\033[33m') C_BAD=$(printf '\033[31m')
else
  C_ACC="" C_DIM="" C_BOLD="" C_OFF="" C_OK="" C_WARN="" C_BAD=""
fi

# wrap INDENT TEXT: later lines are indented so they line up with the first
wrap() {
  if [ -z "$UI_COLS" ]; then
    printf '%s' "$2"
  else
    printf '%s' "$2" | fold -s -w $((UI_COLS - $1)) | sed "2,\$s/^/$(printf '%*s' "$1" '')/"
  fi
}
title() { printf '\n%s✻%s %s%s%s\n\n' "$C_ACC" "$C_OFF" "$C_BOLD" "$*" "$C_OFF"; }
ok() { printf '%s  %s✓%s %s\n' "$UI_CLR" "$C_OK" "$C_OFF" "$(wrap 4 "$*")"; }
note() { printf '  %s•%s %s\n' "$C_DIM" "$C_OFF" "$(wrap 4 "$*")"; }
warn() { printf '  %s!%s %s\n' "$C_WARN" "$C_OFF" "$(wrap 4 "$*")"; }
# ask QUESTION: true only if the answer is yes
ask() {
  printf '    %s\n    %s›%s ' "$(wrap 4 "$1")" "$C_ACC" "$C_OFF"
  answer=""
  # -r is not enough: /dev/tty can be readable yet unopenable (no controlling tty).
  if (: </dev/tty) 2>/dev/null; then
    read -r answer </dev/tty || answer=""
  else
    read -r answer || answer=""
  fi
  [ "$answer" = yes ]
}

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

title "Uninstall claude-termux"

if [ -e "$LAUNCHER" ]; then
  if grep -q 'claude-termux launcher' "$LAUNCHER" 2>/dev/null; then
    rm -f "$LAUNCHER"
    ok "Command claude removed"
    if [ -e "$LAUNCHER.bak" ]; then
      mv "$LAUNCHER.bak" "$LAUNCHER"
      ok "Your previous $LAUNCHER is back"
    fi
  else
    note "Leaving $LAUNCHER, claude-termux did not create it"
  fi
else
  note "No launcher at $LAUNCHER"
fi

for tool in claude-here claude-termux; do
  dest="$PREFIX/bin/$tool"
  if [ -e "$dest" ] && grep -q 'claude-termux launcher' "$dest" 2>/dev/null; then
    rm -f "$dest"
    ok "Command $tool removed"
  fi
done
if [ "$(readlink "$PREFIX/bin/claux")" = claude-termux ]; then
  rm -f "$PREFIX/bin/claux"
  ok "Command claux removed"
fi
# Termux colours written by `claude-termux style theme` (only if still ours).
COLORS="${TERMUX_DIR:-${HOME:-}/.termux}/colors.properties"
if [ -f "$COLORS" ] && grep -q '^# claude-termux style: ' "$COLORS" 2>/dev/null; then
  rm -f "$COLORS"
  ok "Colours removed"
  if [ -e "$COLORS.claude-termux.bak" ]; then
    mv "$COLORS.claude-termux.bak" "$COLORS"
    ok "Your previous colours are back"
  fi
fi
# This script may be running from the copy in $SHARE; sh keeps its open file, so removing it is safe.
rm -rf "$PREFIX/share/claude-termux"

if [ -e "$CONF" ]; then
  rm -f "$CONF"
  ok "Settings removed"
fi

REMOVE_PD=0
if command -v proot-distro >/dev/null 2>&1 && distro_installed; then
  printf '\n'
  warn "Debian is still installed. Removing it deletes EVERYTHING inside it: Claude Code, its login, any files you kept there."
  if ask 'Type "yes" to remove it, anything else to keep it.'; then
    proot-distro remove "$DISTRO"
    ok "Debian removed"
    REMOVE_PD=1
  else
    note "Debian kept. To remove it later: proot-distro remove $DISTRO"
  fi
else
  note "No Debian container found"
  REMOVE_PD=1
fi

if [ "$REMOVE_PD" = 1 ] && command -v proot-distro >/dev/null 2>&1; then
  printf '\n'
  warn "claude-termux no longer needs proot-distro. Keep it if you use it for other distros."
  if ask 'Type "yes" to remove the package, anything else to keep it.'; then
    pkg uninstall -y proot-distro || warn "Could not remove proot-distro. Run: pkg uninstall proot-distro"
  else
    note "proot-distro kept. To remove it later: pkg uninstall proot-distro"
  fi
fi

for p in gum dialog; do
  if command -v "$p" >/dev/null 2>&1; then
    pkg uninstall -y "$p" || warn "Could not remove $p. Run: pkg uninstall $p"
  fi
done
printf '\n  %sUninstalled%s\n' "$C_OK" "$C_OFF"
