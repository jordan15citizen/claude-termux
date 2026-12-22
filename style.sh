#!/bin/sh
# claude-termux style: make the terminal prettier. Opt-in; `style undo` reverses it.
#
#   claude-termux style [all|prompt|tools|termux|theme] [THEME]    default: all
#   claude-termux style undo
#
#   prompt  starship prompt in Debian (Catppuccin Mocha, no Nerd Font needed)
#   tools   eza, bat and zoxide in Debian, behind ls/ll/la/tree, cat and z
#   termux  the same prompt and tools in Termux's own shell (bash and zsh), via pkg
#   theme   Termux colours (~/.termux/colors.properties). THEME is catppuccin-mocha
#           (default) or amoled (true black background, same text colours)
#
# Mechanism: config and package changes only (class b). It adds one marked block to
# ~/.bashrc (Debian and Termux) and ~/.zshrc (Termux, if you use zsh), writes
# ~/.config/claude-termux/, installs packages with apt or pkg, and writes
# ~/.termux/colors.properties (an existing one is backed up).
# No loader, library or Claude Code binary is touched.
set -eu

PREFIX="${PREFIX:-}"
DISTRO="debian"
PD_BASE="${PD_BASE:-$PREFIX/var/lib/proot-distro}"
THEME="${2:-catppuccin-mocha}"
TERMUX_DIR="${TERMUX_DIR:-${HOME:-}/.termux}"
COLORS="$TERMUX_DIR/colors.properties"
MARK_ANY="# claude-termux style: "

# Find the style files: next to this script (checkout) or in the installed copy.
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=""
for d in "$HERE" "$PREFIX/share/claude-termux"; do
  if [ -f "$d/lib/style-distro.sh" ]; then
    SRC="$d/lib"
    break
  fi
done
[ -n "$SRC" ] || {
  printf 'style files not found. Run the installer first (see the README), or run this from a checkout.\n' >&2
  exit 1
}
. "$SRC/ui.sh"

case "$PREFIX" in
  *com.termux*) ;;
  *) die "run this inside Termux." ;;
esac

case "$THEME" in
  catppuccin-mocha | amoled) ;;
  *) die "unknown theme '$THEME' (use: catppuccin-mocha, amoled)" ;;
esac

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
  trap 'rm -rf "$stage"' EXIT
  trap 'exit 130' INT TERM HUP
  cp "$SRC/ui.sh" "$SRC/style-distro.sh" "$SRC/style-shell.sh" "$SRC/style-starship.toml" "$stage/"
  proot-distro login "$DISTRO" --bind "$stage:/mnt" -- \
    env STYLE_ACTION="$1" STYLE_PARTS="$2" sh /mnt/style-distro.sh </dev/null ||
    die "the Debian side failed (see output above)."
}

BEGIN='# >>> claude-termux style >>>'
END='# <<< claude-termux style <<<'
TCFG="${HOME:-}/.config/claude-termux"

strip_block() {
  [ -f "$1" ] || return 0
  tmp=$(mktemp "${TMPDIR:-$PREFIX/tmp}/claude-termux-rc.XXXXXX")
  sed -e "/^$BEGIN\$/,/^$END\$/d" "$1" >"$tmp"
  cat "$tmp" >"$1"
  rm -f "$tmp"
}

add_block() {
  strip_block "$1"
  if [ -s "$1" ] && [ -n "$(tail -c 1 "$1")" ]; then
    printf '\n' >>"$1"
  fi
  {
    printf '%s\n' "$BEGIN"
    printf '[ -f "$HOME/.config/claude-termux/style.sh" ] && . "$HOME/.config/claude-termux/style.sh"\n'
    printf '%s\n' "$END"
  } >>"$1"
}

# Termux's own shell: prompt and tools through pkg, same files as in Debian.
apply_termux() {
  if [ -z "${STYLE_SKIP_PKG:-}" ]; then
    missing=""
    for p in starship eza bat zoxide; do
      dpkg -s "$p" >/dev/null 2>&1 || missing="$missing $p"
    done
    if [ -n "$missing" ]; then
      for p in $missing; do
        step "Installing $p in Termux"
        pkg install -y "$p" || warn "could not install $p, skipping it"
      done
    else
      ok "Termux packages already there"
    fi
  fi
  mkdir -p "$TCFG"
  cp "$SRC/style-shell.sh" "$TCFG/style.sh"
  cp "$SRC/style-starship.toml" "$TCFG/starship.toml"
  add_block "$HOME/.bashrc"
  # zsh only if you use it (Termux's zsh is a separate package).
  if [ -f "$HOME/.zshrc" ] || command -v zsh >/dev/null 2>&1; then
    add_block "$HOME/.zshrc"
  fi
  ok "Termux shell styled; open a new session to see it"
}

undo_termux() {
  strip_block "$HOME/.bashrc"
  strip_block "$HOME/.zshrc"
  rm -f "$TCFG/style.sh" "$TCFG/starship.toml"
  rmdir "$TCFG" 2>/dev/null || true
  ok "Termux: style removed from ~/.bashrc and ~/.zshrc (installed packages stay)"
}

reload() {
  if command -v termux-reload-settings >/dev/null 2>&1; then
    termux-reload-settings || true
  fi
}

apply_theme() {
  mkdir -p "$TERMUX_DIR"
  if [ -f "$COLORS" ] && ! grep -q "^$MARK_ANY" "$COLORS" 2>/dev/null; then
    bak="$COLORS.claude-termux.bak"
    n=0
    while [ -e "$bak" ]; do
      n=$((n + 1))
      bak="$COLORS.claude-termux.bak.$n"
    done
    mv "$COLORS" "$bak"
    ok "Your old colours are kept in $bak"
  fi
  cp "$SRC/style-colors-$THEME.properties" "$COLORS"
  ok "Colours set to $THEME (background $(sed -n 's/^background=//p' "$COLORS"))"
  if command -v termux-reload-settings >/dev/null 2>&1; then
    reload
  else
    warn "termux-reload-settings not found: swipe Termux away from Recents and reopen it"
  fi
  [ "$THEME" != amoled ] || warn "Background still not black? Termux:Styling or a Claude Code theme may be overriding it"
}

undo_theme() {
  if [ -f "$COLORS" ] && grep -q "^$MARK_ANY" "$COLORS" 2>/dev/null; then
    rm -f "$COLORS"
    ok "Colours removed"
    if [ -e "$COLORS.claude-termux.bak" ]; then
      mv "$COLORS.claude-termux.bak" "$COLORS"
      ok "Your previous colours are back"
    fi
    reload
  else
    ok "No claude-termux colours to remove"
  fi
}

what="${1:-all}"
case "$what" in
  undo) title "Undo all styling" ;;
  all | prompt | tools | termux | theme) title "Prettier terminal" ;;
esac
case "$what" in
  all)
    run_distro apply "prompt tools"
    apply_termux
    apply_theme
    ;;
  prompt) run_distro apply "prompt" ;;
  tools) run_distro apply "tools" ;;
  termux) apply_termux ;;
  theme) apply_theme ;;
  undo)
    undo_termux
    undo_theme
    if command -v proot-distro >/dev/null 2>&1 && distro_installed; then
      run_distro undo ""
    fi
    ;;
  -h | --help | help)
    sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'
    ;;
  *) die "unknown option '$what' (use: all, prompt, tools, termux, theme, undo)" ;;
esac
