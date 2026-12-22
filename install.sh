#!/bin/sh
# claude-termux installer: Claude Code on Android via Termux + proot-distro (Debian).
#
#   curl -fsSL https://raw.githubusercontent.com/jordan15citizen/claude-termux/main/install.sh | sh
#   CLAUDE_VERSION=latest sh install.sh      # do not pin
#
# Environment:
#   CLAUDE_VERSION       X.Y.Z | latest | stable   (default: pinned, see below)
#   CLAUDE_FORCE         non-empty => reinstall Claude Code even if version matches
#   CLAUDE_TERMUX_REPO   owner/name used when this script is piped (no local checkout)
#   CLAUDE_TERMUX_REF    branch or tag for that download (default: main)
set -eu

# Installer version (semver). Keep in step with the VERSION file and CHANGELOG.md.
CLAUDE_TERMUX_VERSION="0.9.0"

# Pinned to a build seen working, because some builds crash on arm64 under PRoot
# (2.1.347 to 2.1.353: oven-sh/bun#50912, anthropics/claude-code#117449).
# 2.1.355 works on the maintainer's phone (2026-12-22) but is not confirmed to
# contain the fix. If it crashes: CLAUDE_VERSION=2.1.346
DEFAULT_VERSION="2.1.355"

DISTRO="debian"
REPO="${CLAUDE_TERMUX_REPO:-jordan15citizen/claude-termux}"
REF="${CLAUDE_TERMUX_REF:-main}"
PREFIX="${PREFIX:-}"
CONF="$PREFIX/etc/claude-termux.conf"

# KEEP_PIN=1 marks a version chosen with lock-pin or unlock-pin; it outlives updates
# until another CLAUDE_VERSION is asked for.
saved=$(sed -n 's/^CLAUDE_VERSION=//p' "$CONF" 2>/dev/null) || saved=""
KEEP_PIN="${CLAUDE_TERMUX_KEEP_PIN:-}"
if grep -qx 'KEEP_PIN=1' "$CONF" 2>/dev/null && [ "${CLAUDE_VERSION:-$saved}" = "$saved" ]; then
  KEEP_PIN=1
  CLAUDE_VERSION=$saved
fi
CLAUDE_VERSION="${CLAUDE_VERSION:-$DEFAULT_VERSION}"

# replaced by lib/ui.sh once the payload is there
die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

case "$PREFIX" in
  *com.termux*) ;;
  *) die "this must run inside Termux (\$PREFIX does not contain com.termux). Install Termux from F-Droid or GitHub, not the Play Store." ;;
esac

arch=$(uname -m)
case "$arch" in
  aarch64 | arm64) ;;
  *) die "unsupported architecture '$arch'; only aarch64 is supported." ;;
esac

PINNED=0
case "$CLAUDE_VERSION" in
  latest | stable) ;;
  *[!0-9.]* | "") die "CLAUDE_VERSION must be X.Y.Z, 'stable' or 'latest' (got '$CLAUDE_VERSION')" ;;
  [0-9]*.[0-9]*.[0-9]*) PINNED=1 ;;
  *) die "CLAUDE_VERSION must be X.Y.Z, 'stable' or 'latest' (got '$CLAUDE_VERSION')" ;;
esac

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

WORK=$(mktemp -d "${TMPDIR:-$PREFIX/tmp}/claude-termux.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
trap 'exit 130' INT TERM HUP

SRC=""
if [ -f "$0" ]; then
  self_dir=$(cd "$(dirname "$0")" && pwd)
  if [ -f "$self_dir/lib/distro-setup.sh" ]; then
    SRC="$self_dir"
  fi
fi
if [ -z "$SRC" ]; then
  printf 'Downloading claude-termux from github.com/%s (%s)\n' "$REPO" "$REF"
  mkdir -p "$WORK/src"
  curl -fsSL -o "$WORK/src.tgz" "https://github.com/$REPO/archive/$REF.tar.gz" ||
    die "could not download payload from github.com/$REPO"
  tar -xzf "$WORK/src.tgz" -C "$WORK/src" --strip-components=1 ||
    die "could not unpack payload"
  SRC="$WORK/src"
  [ -f "$SRC/lib/distro-setup.sh" ] || die "payload is missing lib/distro-setup.sh"
fi
. "$SRC/lib/ui.sh"
title "Installing claude-termux $CLAUDE_TERMUX_VERSION"

STAGE="$WORK/stage"
mkdir -p "$STAGE/patches.d"
cp "$SRC/lib/distro-setup.sh" "$SRC/lib/ui.sh" "$STAGE/"
if [ -d "$SRC/patches" ]; then
  for p in "$SRC"/patches/*.sh; do
    [ -f "$p" ] && cp "$p" "$STAGE/patches.d/"
  done
fi

if command -v proot-distro >/dev/null 2>&1; then
  ok "proot-distro already installed"
else
  step "Installing proot-distro"
  pkg install -y proot-distro || die "could not install proot-distro (try: pkg update)"
  ok "proot-distro installed"
fi

if distro_installed; then
  ok "Debian already installed, keeping it"
else
  step "Installing Debian (this downloads a few hundred MB)"
  proot-distro install "$DISTRO" ||
    die "could not install $DISTRO. If it says the container exists or is incomplete, check 'proot-distro list' and, only if it is broken, 'proot-distro remove $DISTRO' then re-run."
  ok "Debian installed"
fi

waiting "Opening Debian"
# Bound onto /mnt, which already exists in the rootfs. stdin is /dev/null so a
# piped install does not make proot-distro try to bind /proc/self/fd/0.
proot-distro login "$DISTRO" --bind "$STAGE:/mnt" -- \
  env CLAUDE_VERSION="$CLAUDE_VERSION" CLAUDE_FORCE="${CLAUDE_FORCE:-}" \
  sh /mnt/distro-setup.sh </dev/null || die "setup inside Debian failed, see above. For a full check run: claude-termux doctor"

if { [ -e "$LAUNCHER" ] || [ -L "$LAUNCHER" ]; } && ! grep -q 'claude-termux launcher' "$LAUNCHER" 2>/dev/null; then
  bak="$LAUNCHER.bak"
  n=0
  while [ -e "$bak" ] || [ -L "$bak" ]; do
    n=$((n + 1))
    bak="$LAUNCHER.bak.$n"
  done
  mv "$LAUNCHER" "$bak"
  warn "Your existing $LAUNCHER was moved to $bak"
fi

if [ "$PINNED" -eq 1 ]; then
  ENVARGS="DISABLE_AUTOUPDATER=1"
else
  ENVARGS=""
fi

{
  printf '#!%s/bin/sh\n' "$PREFIX"
  printf '%s\n' '# claude-termux launcher (generated by install.sh; re-run it to regenerate)'
  printf 'exec proot-distro login %s --shared-tmp -- env %s /root/.local/bin/claude "$@"\n' "$DISTRO" "$ENVARGS"
} >"$LAUNCHER"
chmod +x "$LAUNCHER"

# claude-here (current folder bound at /work) and claude-termux (help, version, doctor,
# update, install, uninstall) are filled in from lib/*.in. A file of that name that is
# not ours is left alone.
SHARE="$PREFIX/share/claude-termux"
for tool in claude-here claude-termux; do
  dest="$PREFIX/bin/$tool"
  if { [ -e "$dest" ] || [ -L "$dest" ]; } && ! grep -q 'claude-termux launcher' "$dest" 2>/dev/null; then
    warn "$dest exists and is not ours; leaving it, not writing $tool"
  else
    sed -e "s|@PREFIX@|$PREFIX|g" -e "s|@DISTRO@|$DISTRO|g" -e "s|@ENVARGS@|$ENVARGS|g" \
      -e "s|@VERSION@|$CLAUDE_TERMUX_VERSION|g" -e "s|@REPO@|$REPO|g" \
      "$SRC/lib/$tool.in" >"$dest" || die "could not write $dest"
    chmod +x "$dest"
  fi
done

claux="$PREFIX/bin/claux"
if [ "$(readlink "$claux")" = claude-termux ] || { ! [ -e "$claux" ] && ! [ -L "$claux" ]; }; then
  ln -sf claude-termux "$claux"
  short=" (short: claux)"
else
  short=""
  warn "$claux exists and is not ours; leaving it"
fi

# Keep a copy of the scripts so `claude-termux doctor|install|uninstall` work offline.
if [ "$SRC" != "$SHARE" ]; then
  mkdir -p "$SHARE/lib" "$SHARE/patches"
  for f in install.sh doctor.sh device.sh clean.sh uninstall.sh style.sh VERSION CHANGELOG.md; do
    [ -f "$SRC/$f" ] && cp "$SRC/$f" "$SHARE/$f"
  done
  cp "$SRC"/lib/* "$SHARE/lib/"
  for p in "$SRC"/patches/*.sh; do
    [ -f "$p" ] && cp "$p" "$SHARE/patches/"
  done
fi

mkdir -p "$(dirname "$CONF")"
printf 'CLAUDE_VERSION=%s\nDISTRO=%s\nCLAUDE_TERMUX_VERSION=%s\n' "$CLAUDE_VERSION" "$DISTRO" "$CLAUDE_TERMUX_VERSION" >"$CONF"
[ -z "$KEEP_PIN" ] || printf 'KEEP_PIN=1\n' >>"$CONF"

ok "Commands ready: claude, claude-here, claude-termux$short"

if [ "$PINNED" -eq 1 ]; then
  updates="off, locked to this version. To change: claude-termux unlock-pin"
else
  updates="on, Claude Code updates itself. To stop: claude-termux lock-pin"
fi
head_ "Done"
row Claude "$CLAUDE_VERSION, inside Debian"
row Updates "$updates"

item() { printf '  %s%s%s  %s\n' "$C_ACC" "$1" "$C_OFF" "$(wrap 5 "$2")"; }
[ -z "$saved" ] || exit 0
head_ "Next"
item 1 "Run claude. The first time, open the link it prints in your browser and paste the code back. Only Claude Code sees your login."
item 2 "To work on a Termux folder, cd into it and run claude-here. Plain claude only sees Debian's files."
item 3 "Before a long session, run termux-wake-lock."
item 4 "Xiaomi, Redmi, POCO: Settings > Apps > Termux > Battery > No restrictions, and lock Termux in Recents."
item 5 "Something wrong? Run claude-termux doctor."
