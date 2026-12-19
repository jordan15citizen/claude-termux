#!/bin/sh
# claude-termux style: make the terminal prettier. Opt-in; `style undo` reverses it.
#
#   claude-termux style [all|prompt|tools|theme]    default: all
#   claude-termux style undo
#
#   prompt  starship prompt in Debian (Catppuccin Mocha, no Nerd Font needed)
#   tools   eza, bat and zoxide in Debian, behind ls/ll/la/tree, cat and z
#   theme   Catppuccin Mocha colours for Termux (~/.termux/colors.properties)
#
# Mechanism: config and package changes only (class b). It adds one marked block to
# Debian's ~/.bashrc and writes ~/.config/claude-termux/ there, installs the packages
# with apt, and writes ~/.termux/colors.properties (an existing one is backed up).
# No loader, library or Claude Code binary is touched.
set -eu

PREFIX="${PREFIX:-}"
DISTRO="debian"
PD_BASE="${PD_BASE:-$PREFIX/var/lib/proot-distro}"
THEME="catppuccin-mocha"
TERMUX_DIR="${TERMUX_DIR:-${HOME:-}/.termux}"
COLORS="$TERMUX_DIR/colors.properties"
MARK="# claude-termux style: $THEME"

say() { printf '==> %s\n' "$*"; }
die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

case "$PREFIX" in
  *com.termux*) ;;
  *) die "run this inside Termux." ;;
esac

# Find the style files: next to this script (checkout) or in the installed copy.
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=""
for d in "$HERE" "$PREFIX/share/claude-termux"; do
  if [ -f "$d/lib/style-distro.sh" ]; then
    SRC="$d/lib"
    break
  fi
done
[ -n "$SRC" ] || die "style files not found. Run the installer first (see the README), or run this from a checkout."

distro_installed() {
  if names=$(proot-distro list -q 2>/dev/null) && [ -n "$names" ]; then
    if printf '%s\n' "$names" | grep -qx "$DISTRO"; then
      return 0
    fi
  fi
  [ -e "$PD_BASE/containers/$DISTRO/rootfs/etc/os-release" ] ||
    [ -e "$PD_BASE/installed-rootfs/$DISTRO/etc/os-release" ]
}

# Run style-distro.sh inside Debian. $1 = action, $2 = parts.
run_distro() {
  command -v proot-distro >/dev/null 2>&1 || die "proot-distro is not installed. Run the claude-termux installer first."
  distro_installed || die "Debian is not installed. Run the claude-termux installer first."
  stage=$(mktemp -d "${TMPDIR:-$PREFIX/tmp}/claude-termux-style.XXXXXX")
  trap 'rm -rf "$stage"' EXIT INT TERM HUP
  cp "$SRC/style-distro.sh" "$SRC/style-shell.sh" "$SRC/style-starship.toml" "$stage/"
  proot-distro login "$DISTRO" --bind "$stage:/mnt" -- \
    env STYLE_ACTION="$1" STYLE_PARTS="$2" sh /mnt/style-distro.sh </dev/null ||
    die "the Debian side failed (see output above)."
}

reload() {
  if command -v termux-reload-settings >/dev/null 2>&1; then
    termux-reload-settings || true
  fi
}

apply_theme() {
  mkdir -p "$TERMUX_DIR"
  if [ -f "$COLORS" ] && ! grep -qx "$MARK" "$COLORS" 2>/dev/null; then
    bak="$COLORS.claude-termux.bak"
    n=0
    while [ -e "$bak" ]; do
      n=$((n + 1))
      bak="$COLORS.claude-termux.bak.$n"
    done
    mv "$COLORS" "$bak"
    say "Your existing colours were moved to $bak"
  fi
  cp "$SRC/style-colors-$THEME.properties" "$COLORS"
  say "Wrote $COLORS ($THEME)"
  reload
}

undo_theme() {
  if [ -f "$COLORS" ] && grep -qx "$MARK" "$COLORS" 2>/dev/null; then
    rm -f "$COLORS"
    say "Removed $COLORS"
    if [ -e "$COLORS.claude-termux.bak" ]; then
      mv "$COLORS.claude-termux.bak" "$COLORS"
      say "Restored your previous colours"
    fi
    reload
  else
    say "No claude-termux colours to remove"
  fi
}

what="${1:-all}"
case "$what" in
  all)
    run_distro apply "prompt tools"
    apply_theme
    ;;
  prompt) run_distro apply "prompt" ;;
  tools) run_distro apply "tools" ;;
  theme) apply_theme ;;
  undo)
    undo_theme
    if command -v proot-distro >/dev/null 2>&1 && distro_installed; then
      run_distro undo ""
    fi
    ;;
  -h | --help | help)
    sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'
    ;;
  *) die "unknown option '$what' (use: all, prompt, tools, theme, undo)" ;;
esac
