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
ACTION=Style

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
    env STYLE_ACTION="$1" STYLE_PARTS="$2" UI_VERB="$VERB" sh /mnt/style-distro.sh </dev/null ||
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
  missing=""
  for p in starship eza bat zoxide; do
    dpkg -s "$p" >/dev/null 2>&1 || missing="$missing $p"
  done
  if [ -z "${STYLE_SKIP_PKG:-}" ] && [ -n "$missing" ]; then
    block "Installing Termux Tools"
    failed=" "
    for p in $missing; do
      pkg install -y "$p" || failed="$failed$p "
    done
  fi
  block "Termux Shell"
  for p in starship eza bat zoxide; do
    case "${failed:-}" in
      *" $p "*) warn "$p" "Could not install it" ;;
      *) ok "$p" "Installed" ;;
    esac
  done
  mkdir -p "$TCFG"
  cp "$SRC/style-shell.sh" "$TCFG/style.sh"
  cp "$SRC/style-starship.toml" "$TCFG/starship.toml"
  add_block "$HOME/.bashrc"
  # zsh only if you use it (Termux's zsh is a separate package).
  if [ -f "$HOME/.zshrc" ] || command -v zsh >/dev/null 2>&1; then
    add_block "$HOME/.zshrc"
  fi
  ok "Style" "On"
  info "To See It" "Open a new session"
}

undo_termux() {
  block "Termux Shell"
  strip_block "$HOME/.bashrc"
  strip_block "$HOME/.zshrc"
  rm -f "$TCFG/style.sh" "$TCFG/starship.toml"
  rmdir "$TCFG" 2>/dev/null || true
  ok "Style" "Removed"
  info "Packages" "Kept"
}

reload() {
  if command -v termux-reload-settings >/dev/null 2>&1; then
    termux-reload-settings || true
  fi
}

apply_theme() {
  block "Colours"
  mkdir -p "$TERMUX_DIR"
  if [ -f "$COLORS" ] && ! grep -q "^$MARK_ANY" "$COLORS" 2>/dev/null; then
    bak="$COLORS.claude-termux.bak"
    n=0
    while [ -e "$bak" ]; do
      n=$((n + 1))
      bak="$COLORS.claude-termux.bak.$n"
    done
    mv "$COLORS" "$bak"
    info "Old Colours" "Kept in $bak"
  fi
  cp "$SRC/style-colors-$THEME.properties" "$COLORS"
  ok "Theme" "$THEME"
  info "Background" "$(sed -n 's/^background=//p' "$COLORS")"
  if command -v termux-reload-settings >/dev/null 2>&1; then
    reload
  else
    warn "Reload" "Swipe Termux away from Recents and reopen it"
  fi
  [ "$THEME" != amoled ] || info "Not Black?" "Termux:Styling or a Claude Code theme may be overriding it"
}

undo_theme() {
  block "Colours"
  if [ -f "$COLORS" ] && grep -q "^$MARK_ANY" "$COLORS" 2>/dev/null; then
    rm -f "$COLORS"
    ok "Theme" "Removed"
    if [ -e "$COLORS.claude-termux.bak" ]; then
      mv "$COLORS.claude-termux.bak" "$COLORS"
      ok "Old Colours" "Restored"
    fi
    reload
  else
    info "Theme" "None of ours"
  fi
}

what="${1:-all}"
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
    exit 0
    ;;
  *) die "unknown option '$what' (use: all, prompt, tools, termux, theme, undo)" ;;
esac
if [ "$what" = undo ]; then success "Back to the plain recipe"; else success "Nicely decorated"; fi
