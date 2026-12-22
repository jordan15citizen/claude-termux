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
ok() { line "$C_OK" "$@"; }
warn() { line "$C_WARN" "$@"; }
bad() {
  line "$C_BAD" "$1" "$2" "Fix: $3"
  FAILS=$((FAILS + 1))
}
ACTION=Doctor began=$(date +%s)
pick() { shift $(($$ % $#)) && printf '%s' "$1"; }
VERB=$(pick Baking Brewing Simmering Kneading Whisking Toasting Stirring Proofing Marinating Caramelizing \
  Cooking Percolating Pondering Musing Noodling Tinkering Puttering Conjuring Hatching Moseying \
  Booping Vibing Wandering Doodling Shuffling Untangling Crunching Combobulating Spelunking Sprouting)
# waiting TEXT: shown with "✻ Baking…" two lines below, until the next line replaces both
waiting() {
  [ -n "$UI_COLS" ] || return 0
  trap 'printf "%s" "$UI_CLR"; exit 130' INT
  printf '%s\033[?7l\n\n%s✻ %s…%s\033[2A\r  %s%s  %s…%s\033[?7h' "$UI_CLR" "$C_ACC" "$VERB" "$C_OFF" \
    "$C_DIM" "$corner" "$*" "$C_OFF"
}
# closing COLOUR TEXT MESSAGE: the last lines of a command, "✻ TEXT 12s [Action - $ACTION]" and MESSAGE
closing() {
  secs=$(($(date +%s) - began))
  [ "$secs" -lt 60 ] || secs="$((secs / 60))m $((secs % 60))"
  printf '%s\n%s✻%s %s%s%s\n' "$UI_CLR" "$1" "$C_OFF" "$C_DIM" "$(wrap 2 "$2 ${secs}s [Action - $ACTION]")" "$C_OFF"
  printf '  %s⎿%s  %s%s%s\n' "$C_DIM" "$C_OFF" "$1" "$(wrap 5 "$3")" "$C_OFF"
}
success() { closing "$C_OK" "${VERB%ing}ed for" "$1"; }
failure() { closing "$C_BAD" "Burnt after" "$1"; }

block "Setup"
case "$PREFIX" in
  *com.termux*) ok "Termux" "Running" ;;
  *)
    bad "Termux" "Not running in it (\$PREFIX='$PREFIX')" "run this inside the Termux app (F-Droid/GitHub build)"
    exit 1
    ;;
esac

arch=$(uname -m)
case "$arch" in
  aarch64 | arm64) ok "Architecture" "$arch" ;;
  *) bad "Architecture" "$arch is not supported" "only aarch64 devices are supported" ;;
esac

if command -v proot-distro >/dev/null 2>&1; then
  ok "PRoot-Distro" "Installed"
  HAVE_PD=1
else
  bad "PRoot-Distro" "Missing" "pkg install -y proot-distro   (or re-run ./install.sh)"
  HAVE_PD=0
fi

waiting "Looking for Debian"
if [ "$HAVE_PD" -eq 1 ] && distro_installed; then
  ok "Debian" "Installed"
  HAVE_DEB=1
else
  bad "Debian" "Missing (not listed by proot-distro, no rootfs under $PD_BASE)" "proot-distro install debian   (or re-run ./install.sh). If it says the container exists but is broken: proot-distro remove debian, then re-run"
  HAVE_DEB=0
fi

block "Claude Code"
waiting "Looking inside Debian"
# Ask the container itself, so this works with any proot-distro storage layout.
if [ "$HAVE_DEB" -eq 1 ] && proot-distro login "$DISTRO" -- test -x /root/.local/bin/claude </dev/null >/dev/null 2>&1; then
  ok "Claude Code" "Installed"
  HAVE_BIN=1
else
  bad "Claude Code" "Missing in Debian" "re-run ./install.sh (add CLAUDE_FORCE=1 to force a reinstall)"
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
    # --version also works on builds that crash in a session (Bun 1.5.0 bug)
    ok "Code Version" "${INSTALLED:-$VLINE}" "If claude still panics, see Troubleshooting in the README"
  else
    bad "Code Version" "Did not start, exit code $rc: $(printf '%s\n' "$out" | head -n 1)" "re-run: CLAUDE_FORCE=1 ./install.sh"
  fi
fi

PINNED=""
if [ -f "$CONF" ]; then
  PINNED=$(sed -n 's/^CLAUDE_VERSION=//p' "$CONF" | head -n 1)
fi
if [ -z "$PINNED" ]; then
  bad "Settings" "Missing ($CONF)" "run ./install.sh"
else
  case "$PINNED" in
    latest | stable) ok "Lock" "Off, follows $PINNED" ;;
    *)
      if [ -z "$INSTALLED" ]; then
        warn "Lock" "$PINNED, but the installed version is unknown"
      elif [ "$INSTALLED" = "$PINNED" ]; then
        ok "Lock" "On, version matches"
      else
        bad "Lock" "$PINNED, but $INSTALLED is installed" "CLAUDE_FORCE=1 ./install.sh   (or CLAUDE_VERSION=$INSTALLED ./install.sh to adopt it)"
      fi
      ;;
  esac
fi

launcher=1
if [ -x "$LAUNCHER" ] && grep -q 'claude-termux launcher' "$LAUNCHER" 2>/dev/null; then
  case "$PINNED" in
    latest | stable | "") ;;
    *)
      if grep -q 'DISABLE_AUTOUPDATER=1' "$LAUNCHER"; then
        ok "Updates" "Off"
      else
        bad "Updates" "On, but the version is locked" "re-run ./install.sh"
      fi
      ;;
  esac
else
  launcher=""
fi

block "Commands"
if [ -n "$launcher" ]; then
  ok "claude" "Installed"
else
  bad "claude" "Missing or not ours ($LAUNCHER)" "re-run ./install.sh"
fi

# extra commands (warn only: installs from before 0.2 do not have them)
for c in claude-termux claude-here; do
  if [ -x "$PREFIX/bin/$c" ]; then
    ok "$c" "Installed"
  else
    warn "$c" "Missing" "Re-run the install one-liner to get it"
  fi
done

if [ "$FAILS" -eq 0 ]; then
  success "Cooked just right"
  exit 0
fi
failure "Needs more time in the oven, problems found: $FAILS, fixes above"
exit 1
