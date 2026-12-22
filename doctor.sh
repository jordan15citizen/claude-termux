#!/bin/sh
# claude-termux doctor: checks the install and prints the exact fix for each failure.
# Exit status: 0 if all checks pass, 1 otherwise. Read-only; changes nothing.
set -u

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
FAILS=0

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
warn() { printf '%s  %s!%s %s\n' "$UI_CLR" "$C_WARN" "$C_OFF" "$(wrap 4 "$*")"; }
fix_() { printf '    %s→%s %s\n' "$C_ACC" "$C_OFF" "$(wrap 6 "$*")"; }
bad() {
  printf '%s  %s✗%s %s\n' "$UI_CLR" "$C_BAD" "$C_OFF" "$(wrap 4 "$1")"
  fix_ "$2"
  FAILS=$((FAILS + 1))
}
waiting() { [ -z "$UI_COLS" ] || printf '\033[?7l  %s… %s%s\033[?7h' "$C_DIM" "$*" "$C_OFF"; }

title "Check my install"

case "$PREFIX" in
  *com.termux*) ok "Running in Termux" ;;
  *)
    bad "Not running in Termux (\$PREFIX='$PREFIX')" "run this inside the Termux app (F-Droid/GitHub build)"
    exit 1
    ;;
esac

arch=$(uname -m)
case "$arch" in
  aarch64 | arm64) ok "Architecture $arch" ;;
  *) bad "Unsupported architecture '$arch'" "only aarch64 devices are supported" ;;
esac

if command -v proot-distro >/dev/null 2>&1; then
  ok "proot-distro installed"
  HAVE_PD=1
else
  bad "proot-distro missing" "pkg install -y proot-distro   (or re-run ./install.sh)"
  HAVE_PD=0
fi

waiting "Looking for Debian"
if [ "$HAVE_PD" -eq 1 ] && distro_installed; then
  ok "Debian installed"
  HAVE_DEB=1
else
  bad "Debian not installed (not listed by proot-distro, no rootfs under $PD_BASE)" "proot-distro install debian   (or re-run ./install.sh). If it says the container exists but is broken: proot-distro remove debian, then re-run"
  HAVE_DEB=0
fi

waiting "Looking inside Debian"
# Ask the container itself, so this works with any proot-distro storage layout.
if [ "$HAVE_DEB" -eq 1 ] && proot-distro login "$DISTRO" -- test -x /root/.local/bin/claude </dev/null >/dev/null 2>&1; then
  ok "Claude Code is in Debian"
  HAVE_BIN=1
else
  bad "Claude Code missing in Debian" "re-run ./install.sh (add CLAUDE_FORCE=1 to force a reinstall)"
  HAVE_BIN=0
fi

INSTALLED=""
if [ "$HAVE_BIN" -eq 1 ] && [ "$HAVE_PD" -eq 1 ]; then
  waiting "Starting Claude Code"
  out=$(proot-distro login "$DISTRO" --shared-tmp -- env DISABLE_AUTOUPDATER=1 /root/.local/bin/claude --version </dev/null 2>&1)
  rc=$?
  if [ "$rc" -eq 0 ]; then
    INSTALLED=$(printf '%s\n' "$out" | sed -n 's/^\([0-9][0-9.]*\).*/\1/p' | head -n 1)
    # proot-distro may print warnings before the version; show the version line.
    VLINE=$(printf '%s\n' "$out" | grep '^[0-9]' | head -n 1)
    [ -n "$VLINE" ] || VLINE=$(printf '%s\n' "$out" | head -n 1)
    ok "Claude Code answers: $VLINE"
    warn "--version succeeds even on builds that crash in the TUI (Bun 1.5.0 bug); see README troubleshooting if 'claude' panics"
  else
    bad "claude --version failed (exit $rc): $(printf '%s\n' "$out" | head -n 1)" "re-run: CLAUDE_FORCE=1 ./install.sh"
  fi
fi

PINNED=""
if [ -f "$CONF" ]; then
  PINNED=$(sed -n 's/^CLAUDE_VERSION=//p' "$CONF" | head -n 1)
fi
if [ -z "$PINNED" ]; then
  bad "No install state found ($CONF)" "run ./install.sh"
else
  case "$PINNED" in
    latest | stable) ok "Version not locked (follows $PINNED)" ;;
    *)
      if [ -z "$INSTALLED" ]; then
        warn "Cannot compare: installed version unknown (pin is $PINNED)"
      elif [ "$INSTALLED" = "$PINNED" ]; then
        ok "Installed version matches pin ($PINNED)"
      else
        bad "Installed $INSTALLED but pin is $PINNED" "CLAUDE_FORCE=1 ./install.sh   (or CLAUDE_VERSION=$INSTALLED ./install.sh to adopt it)"
      fi
      ;;
  esac
fi

if [ -x "$LAUNCHER" ] && grep -q 'claude-termux launcher' "$LAUNCHER" 2>/dev/null; then
  ok "Launcher present"
  case "$PINNED" in
    latest | stable | "") ;;
    *)
      if grep -q 'DISABLE_AUTOUPDATER=1' "$LAUNCHER"; then
        ok "Auto-updater off"
      else
        bad "Pinned to $PINNED but launcher does not set DISABLE_AUTOUPDATER=1" "re-run ./install.sh"
      fi
      ;;
  esac
else
  bad "Launcher missing or not ours ($LAUNCHER)" "re-run ./install.sh"
fi

# extra commands (warn only: installs from before 0.2 do not have them)
if [ -x "$PREFIX/bin/claude-termux" ] && [ -x "$PREFIX/bin/claude-here" ]; then
  ok "claude-termux and claude-here present"
else
  warn "claude-termux / claude-here missing; re-run the install one-liner to get them"
fi

printf '\n'
if [ "$FAILS" -eq 0 ]; then
  printf '  %sAll checks passed%s\n' "$C_OK" "$C_OFF"
  exit 0
fi
printf '  %s%s failed%s, see the → lines above\n' "$C_BAD" "$FAILS" "$C_OFF"
exit 1
