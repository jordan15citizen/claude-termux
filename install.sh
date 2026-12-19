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
CLAUDE_TERMUX_VERSION="0.4.1"

# Pinned because Claude Code >= 2.1.347 bundles Bun 1.5.0, which panics on
# arm64 under PRoot (oven-sh/bun#50912, anthropics/claude-code#117449).
# Re-checked 2026-12-18: fix merged in Bun, but not in any released build.
DEFAULT_VERSION="2.1.346"

CLAUDE_VERSION="${CLAUDE_VERSION:-$DEFAULT_VERSION}"
DISTRO="debian"
REPO="${CLAUDE_TERMUX_REPO:-jordan15citizen/claude-termux}"
REF="${CLAUDE_TERMUX_REF:-main}"
PREFIX="${PREFIX:-}"

# Colour only on a terminal, and never when NO_COLOR is set (https://no-color.org).
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  C_STEP=$(printf '\033[1;36m') C_OK=$(printf '\033[1;32m') C_OFF=$(printf '\033[0m')
else
  C_STEP="" C_OK="" C_OFF=""
fi
if [ -t 2 ] && [ -z "${NO_COLOR:-}" ]; then
  C_ERR=$(printf '\033[1;31m') C_ERR_OFF=$(printf '\033[0m')
else
  C_ERR="" C_ERR_OFF=""
fi

msg() { printf '%s\n' "$*"; }
step() { printf '%s==>%s %s\n' "$C_STEP" "$C_OFF" "$*"; }
die() {
  printf '%serror:%s %s\n' "$C_ERR" "$C_ERR_OFF" "$*" >&2
  exit 1
}

# ---- preflight --------------------------------------------------------------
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
CONF="$PREFIX/etc/claude-termux.conf"

# ---- payload (lib/ and patches/) -------------------------------------------
WORK=$(mktemp -d "${TMPDIR:-$PREFIX/tmp}/claude-termux.XXXXXX")
trap 'rm -rf "$WORK"' EXIT INT TERM HUP

SRC=""
if [ -f "$0" ]; then
  self_dir=$(cd "$(dirname "$0")" && pwd)
  if [ -f "$self_dir/lib/distro-setup.sh" ]; then
    SRC="$self_dir"
  fi
fi
if [ -z "$SRC" ]; then
  step "Downloading claude-termux payload from github.com/$REPO ($REF)"
  mkdir -p "$WORK/src"
  curl -fsSL -o "$WORK/src.tgz" "https://github.com/$REPO/archive/$REF.tar.gz" ||
    die "could not download payload from github.com/$REPO"
  tar -xzf "$WORK/src.tgz" -C "$WORK/src" --strip-components=1 ||
    die "could not unpack payload"
  SRC="$WORK/src"
  [ -f "$SRC/lib/distro-setup.sh" ] || die "payload is missing lib/distro-setup.sh"
fi

STAGE="$WORK/stage"
mkdir -p "$STAGE/patches.d"
cp "$SRC/lib/distro-setup.sh" "$STAGE/distro-setup.sh"
if [ -d "$SRC/patches" ]; then
  for p in "$SRC"/patches/*.sh; do
    [ -f "$p" ] && cp "$p" "$STAGE/patches.d/"
  done
fi

# ---- proot-distro + Debian ---------------------------------------------------
if command -v proot-distro >/dev/null 2>&1; then
  step "proot-distro already installed"
else
  step "Installing proot-distro"
  pkg install -y proot-distro || die "could not install proot-distro (try: pkg update)"
fi

if distro_installed; then
  step "Debian already installed, keeping it"
else
  step "Installing Debian (this downloads a few hundred MB)"
  proot-distro install "$DISTRO" ||
    die "could not install $DISTRO. If it says the container exists or is incomplete, check 'proot-distro list' and, only if it is broken, 'proot-distro remove $DISTRO' then re-run."
fi

# ---- in-distro setup ---------------------------------------------------------
step "Setting up Claude Code inside Debian (version: $CLAUDE_VERSION)"
# Bound onto /mnt, which already exists in the rootfs. stdin is /dev/null so a
# piped install does not make proot-distro try to bind /proc/self/fd/0.
proot-distro login "$DISTRO" --bind "$STAGE:/mnt" -- \
  env CLAUDE_VERSION="$CLAUDE_VERSION" CLAUDE_FORCE="${CLAUDE_FORCE:-}" \
  sh /mnt/distro-setup.sh </dev/null || die "in-distro setup failed (see output above). Run ./doctor.sh for diagnostics."

# ---- launcher + state --------------------------------------------------------
step "Writing launcher $LAUNCHER"
if { [ -e "$LAUNCHER" ] || [ -L "$LAUNCHER" ]; } && ! grep -q 'claude-termux launcher' "$LAUNCHER" 2>/dev/null; then
  bak="$LAUNCHER.bak"
  n=0
  while [ -e "$bak" ] || [ -L "$bak" ]; do
    n=$((n + 1))
    bak="$LAUNCHER.bak.$n"
  done
  mv "$LAUNCHER" "$bak"
  msg "    existing $LAUNCHER moved to $bak"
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
    msg "    $dest exists and is not ours; leaving it, not writing $tool"
  else
    sed -e "s|@PREFIX@|$PREFIX|g" -e "s|@DISTRO@|$DISTRO|g" -e "s|@ENVARGS@|$ENVARGS|g" \
      -e "s|@VERSION@|$CLAUDE_TERMUX_VERSION|g" -e "s|@REPO@|$REPO|g" \
      "$SRC/lib/$tool.in" >"$dest" || die "could not write $dest"
    chmod +x "$dest"
  fi
done

# Keep a copy of the scripts so `claude-termux doctor|install|uninstall` work offline.
if [ "$SRC" != "$SHARE" ]; then
  mkdir -p "$SHARE/lib" "$SHARE/patches"
  for f in install.sh doctor.sh uninstall.sh style.sh VERSION; do
    [ -f "$SRC/$f" ] && cp "$SRC/$f" "$SHARE/$f"
  done
  cp "$SRC"/lib/* "$SHARE/lib/"
  for p in "$SRC"/patches/*.sh; do
    [ -f "$p" ] && cp "$p" "$SHARE/patches/"
  done
fi

mkdir -p "$(dirname "$CONF")"
printf 'CLAUDE_VERSION=%s\nDISTRO=%s\nCLAUDE_TERMUX_VERSION=%s\n' "$CLAUDE_VERSION" "$DISTRO" "$CLAUDE_TERMUX_VERSION" >"$CONF"

# ---- summary -----------------------------------------------------------------
msg ""
printf '%sDone.%s\n' "$C_OK" "$C_OFF"
msg "  claude-termux : $CLAUDE_TERMUX_VERSION"
msg "  Claude Code : $CLAUDE_VERSION (inside proot $DISTRO)"
if [ "$PINNED" -eq 1 ]; then
  msg "  Auto-update : OFF (pinned; see README to unpin)"
else
  msg "  Auto-update : default"
fi
msg "  Launchers   : claude, claude-here (current folder), claude-termux (help, doctor, update, uninstall)"
msg ""
msg "Next steps:"
msg "  1. Run:  claude"
msg "     First run asks you to log in: open the URL it prints in your phone's"
msg "     browser, then paste the code back. Credentials are handled by Claude Code only."
msg "  2. Long sessions: run 'termux-wake-lock' (or use the Termux notification's Acquire wakelock)."
msg "  3. HyperOS/MIUI: Settings > Apps > Termux > Battery > 'No restrictions',"
msg "     and lock Termux in the Recents screen so it is not killed."
msg "  4. Claude only sees the Debian filesystem. To work on a Termux folder, cd into"
msg "     it and run:  claude-here   (see 'Binding project folders' in the README)."
msg "  5. Problems? Run:  claude-termux doctor      (all commands: claude-termux --help)"
msg ""
msg "Note: the installer may have warned that ~/.local/bin is not in PATH. That is"
msg "harmless; the launcher uses the absolute path."
