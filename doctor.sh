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

# Colour only on a terminal, and never when NO_COLOR is set (https://no-color.org).
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  C_OK=$(printf '\033[32m') C_BAD=$(printf '\033[1;31m') C_WARN=$(printf '\033[33m') C_OFF=$(printf '\033[0m')
else
  C_OK="" C_BAD="" C_WARN="" C_OFF=""
fi

ok() { printf '[%s ok %s] %s\n' "$C_OK" "$C_OFF" "$*"; }
bad() {
  printf '[%sFAIL%s] %s\n       fix: %s\n' "$C_BAD" "$C_OFF" "$1" "$2"
  FAILS=$((FAILS + 1))
}
warn() { printf '[%swarn%s] %s\n' "$C_WARN" "$C_OFF" "$*"; }

case "$PREFIX" in
  *com.termux*) ok "running in Termux" ;;
  *)
    bad "not running in Termux (\$PREFIX='$PREFIX')" "run this inside the Termux app (F-Droid/GitHub build)"
    printf '\n%s check(s) failed.\n' "$FAILS"
    exit 1
    ;;
esac

arch=$(uname -m)
case "$arch" in
  aarch64 | arm64) ok "architecture $arch" ;;
  *) bad "unsupported architecture '$arch'" "only aarch64 devices are supported" ;;
esac

if command -v proot-distro >/dev/null 2>&1; then
  ok "proot-distro installed"
  HAVE_PD=1
else
  bad "proot-distro missing" "pkg install -y proot-distro   (or re-run ./install.sh)"
  HAVE_PD=0
fi

if [ "$HAVE_PD" -eq 1 ] && distro_installed; then
  ok "Debian installed"
  HAVE_DEB=1
else
  bad "Debian not installed (not listed by proot-distro, no rootfs under $PD_BASE)" "proot-distro install debian   (or re-run ./install.sh). If it says the container exists but is broken: proot-distro remove debian, then re-run"
  HAVE_DEB=0
fi

# Ask the container itself, so this works with any proot-distro storage layout.
if [ "$HAVE_DEB" -eq 1 ] && proot-distro login "$DISTRO" -- test -x /root/.local/bin/claude </dev/null >/dev/null 2>&1; then
  ok "claude binary present in Debian"
  HAVE_BIN=1
else
  bad "claude binary missing in Debian" "re-run ./install.sh (add CLAUDE_FORCE=1 to force a reinstall)"
  HAVE_BIN=0
fi

INSTALLED=""
if [ "$HAVE_BIN" -eq 1 ] && [ "$HAVE_PD" -eq 1 ]; then
  out=$(proot-distro login "$DISTRO" --shared-tmp -- env DISABLE_AUTOUPDATER=1 /root/.local/bin/claude --version </dev/null 2>&1)
  rc=$?
  if [ "$rc" -eq 0 ]; then
    INSTALLED=$(printf '%s\n' "$out" | sed -n 's/^\([0-9][0-9.]*\).*/\1/p' | head -n 1)
    # proot-distro may print warnings before the version; show the version line.
    VLINE=$(printf '%s\n' "$out" | grep '^[0-9]' | head -n 1)
    [ -n "$VLINE" ] || VLINE=$(printf '%s\n' "$out" | head -n 1)
    ok "claude --version -> $VLINE"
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
  bad "no install state found ($CONF)" "run ./install.sh"
else
  case "$PINNED" in
    latest | stable) ok "not pinned (CLAUDE_VERSION=$PINNED)" ;;
    *)
      if [ -z "$INSTALLED" ]; then
        warn "cannot compare: installed version unknown (pin is $PINNED)"
      elif [ "$INSTALLED" = "$PINNED" ]; then
        ok "installed version matches pin ($PINNED)"
      else
        bad "installed $INSTALLED but pin is $PINNED" "CLAUDE_FORCE=1 ./install.sh   (or CLAUDE_VERSION=$INSTALLED ./install.sh to adopt it)"
      fi
      ;;
  esac
fi

if [ -x "$LAUNCHER" ] && grep -q 'claude-termux launcher' "$LAUNCHER" 2>/dev/null; then
  ok "launcher present: $LAUNCHER"
  case "$PINNED" in
    latest | stable | "") ;;
    *)
      if grep -q 'DISABLE_AUTOUPDATER=1' "$LAUNCHER"; then
        ok "auto-updater disabled in launcher"
      else
        bad "pinned to $PINNED but launcher does not set DISABLE_AUTOUPDATER=1" "re-run ./install.sh"
      fi
      ;;
  esac
else
  bad "launcher missing or not ours ($LAUNCHER)" "re-run ./install.sh"
fi

# extra commands (warn only: installs from before 0.2 do not have them)
if [ -x "$PREFIX/bin/claude-termux" ] && [ -x "$PREFIX/bin/claude-here" ]; then
  ok "claude-termux and claude-here present"
else
  warn "claude-termux / claude-here missing; re-run the install one-liner to get them"
fi

if command -v dialog >/dev/null 2>&1; then
  ok "dialog present (claude-termux menu)"
else
  warn "dialog missing, so the menu will not open; run: pkg install dialog"
fi

printf '\n'
if [ "$FAILS" -eq 0 ]; then
  printf '%sAll checks passed.%s\n' "$C_OK" "$C_OFF"
  exit 0
fi
printf '%s%s check(s) failed.%s\n' "$C_BAD" "$FAILS" "$C_OFF"
exit 1
