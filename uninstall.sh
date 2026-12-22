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

UI_COLS="" UI_CLR="" corner=" "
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
  C_ACC="" C_DIM="" C_BOLD="" C_OFF="" C_OK="" C_WARN="! " C_BAD="✗ "
fi

# wrap INDENT TEXT: later lines are indented so they line up with the first
wrap() {
  if [ -z "$UI_COLS" ]; then
    printf '%s' "$2"
  else
    printf '%s' "$2" | fold -s -w $((UI_COLS - $1)) | sed "2,\$s/^/$(printf '%*s' "$1" '')/"
  fi
}
# block TEXT [COLOUR]: a ● with a blank line above it; the lines after it hang under it
block() {
  printf '%s\n%s●%s %s%s%s\n' "$UI_CLR" "${2:-$C_ACC}" "$C_OFF" "$C_BOLD" "$(wrap 2 "$1")" "$C_OFF"
  corner=⎿
}
# line COLOUR NAME STATE [HINT]: "NAME — STATE"
line() {
  text=$(wrap 5 "$2 — $3")
  printf '%s  %s%s%s  %s%s—%s %s%s%s\n' "$UI_CLR" "$C_DIM" "$corner" "$C_OFF" \
    "${text%%— *}" "$C_DIM" "$C_OFF" "$1" "${text#*— }" "$C_OFF"
  corner=" "
  [ -z "${4:-}" ] || printf '       %s%s%s\n' "$C_DIM" "$(wrap 7 "$4")" "$C_OFF"
}
info() { line "" "$@"; }
ok() { line "$C_OK" "$@"; }
warn() { line "$C_WARN" "$@"; }
# ask: true only if the answer is yes
ask() {
  printf '     Type "yes" to remove, Enter to keep\n     %s›%s ' "$C_ACC" "$C_OFF"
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

block "Uninstall"
if [ -e "$LAUNCHER" ]; then
  if grep -q 'claude-termux launcher' "$LAUNCHER" 2>/dev/null; then
    rm -f "$LAUNCHER"
    ok "claude" "Removed"
    if [ -e "$LAUNCHER.bak" ]; then
      mv "$LAUNCHER.bak" "$LAUNCHER"
      ok "Old claude Command" "Restored"
    fi
  else
    info "claude" "Left alone, not ours"
  fi
else
  info "claude" "Not there"
fi

for tool in claude-here claude-termux; do
  dest="$PREFIX/bin/$tool"
  if [ -e "$dest" ] && grep -q 'claude-termux launcher' "$dest" 2>/dev/null; then
    rm -f "$dest"
    ok "$tool" "Removed"
  fi
done
if [ "$(readlink "$PREFIX/bin/claux")" = claude-termux ]; then
  rm -f "$PREFIX/bin/claux"
  ok "claux" "Removed"
fi
# Termux colours written by `claude-termux style theme` (only if still ours).
COLORS="${TERMUX_DIR:-${HOME:-}/.termux}/colors.properties"
if [ -f "$COLORS" ] && grep -q '^# claude-termux style: ' "$COLORS" 2>/dev/null; then
  rm -f "$COLORS"
  ok "Colours" "Removed"
  if [ -e "$COLORS.claude-termux.bak" ]; then
    mv "$COLORS.claude-termux.bak" "$COLORS"
    ok "Old Colours" "Restored"
  fi
fi
# This script may be running from the copy in $SHARE; sh keeps its open file, so removing it is safe.
rm -rf "$PREFIX/share/claude-termux"

if [ -e "$CONF" ]; then
  rm -f "$CONF"
  ok "Settings" "Removed"
fi

REMOVE_PD=0
if command -v proot-distro >/dev/null 2>&1 && distro_installed; then
  block "Remove Debian Too?" "$C_WARN"
  line "$C_BAD" "Claude Code" "Will be deleted"
  line "$C_BAD" "Its Login" "Will be deleted"
  line "$C_BAD" "Your Files in Debian" "Will be deleted"
  if ask; then
    proot-distro remove "$DISTRO"
    ok "Debian" "Removed"
    REMOVE_PD=1
  else
    ok "Debian" "Kept"
    info "Remove Later" "proot-distro remove $DISTRO"
  fi
else
  info "Debian" "Not installed"
  REMOVE_PD=1
fi

if [ "$REMOVE_PD" = 1 ] && command -v proot-distro >/dev/null 2>&1; then
  block "Remove PRoot-Distro Too?" "$C_WARN"
  info "Claude-Termux" "No longer needs it"
  info "Other Distros" "Need it, if you have any"
  if ask; then
    pkg uninstall -y proot-distro || warn "proot-distro" "Could not remove it" "Run: pkg uninstall proot-distro"
  else
    ok "PRoot-Distro" "Kept"
    info "Remove Later" "pkg uninstall proot-distro"
  fi
fi

for p in gum dialog; do
  if command -v "$p" >/dev/null 2>&1; then
    pkg uninstall -y "$p" || warn "$p" "Could not remove it" "Run: pkg uninstall $p"
  fi
done
block "Uninstalled" "$C_OK"
