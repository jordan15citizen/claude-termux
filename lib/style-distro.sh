#!/bin/sh
# claude-termux style: in-distro half. Runs INSIDE proot Debian (as root), with the
# style files bound at /mnt by style.sh. Idempotent.
#
# Environment:
#   STYLE_ACTION     apply | undo        (default: apply)
#   STYLE_PARTS      space list of: prompt tools   (default: both)
#   STYLE_SRC        where the style files are     (default: /mnt)
#   STYLE_SKIP_APT   non-empty => do not run apt   (for tests only)
set -eu

ACTION="${STYLE_ACTION:-apply}"
PARTS="${STYLE_PARTS:-prompt tools}"
SRC="${STYLE_SRC:-/mnt}"
CFG="$HOME/.config/claude-termux"
RC="$HOME/.bashrc"
BEGIN='# >>> claude-termux style >>>'
END='# <<< claude-termux style <<<'

say() { printf '==> %s\n' "$*"; }

# Drop our marked block from ~/.bashrc, leaving everything else untouched.
strip_block() {
  [ -f "$RC" ] || return 0
  tmp=$(mktemp)
  sed -e "/^$BEGIN\$/,/^$END\$/d" "$RC" >"$tmp"
  cat "$tmp" >"$RC"
  rm -f "$tmp"
}

if [ "$ACTION" = "undo" ]; then
  strip_block
  rm -f "$CFG/style.sh" "$CFG/starship.toml"
  rmdir "$CFG" 2>/dev/null || true
  say "Removed the style block from ~/.bashrc and the style files (installed packages are kept)"
  exit 0
fi

pkgs=""
for part in $PARTS; do
  case "$part" in
    prompt) pkgs="$pkgs starship" ;;
    tools) pkgs="$pkgs eza bat zoxide" ;;
    *)
      printf 'style-distro: unknown part "%s"\n' "$part" >&2
      exit 2
      ;;
  esac
done

missing=""
for p in $pkgs; do
  dpkg -s "$p" >/dev/null 2>&1 || missing="$missing $p"
done
if [ -z "${STYLE_SKIP_APT:-}" ] && [ -n "$missing" ]; then
  say "Installing Debian packages:$missing"
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  # One at a time: a package missing from this Debian release must not block the others.
  for p in $missing; do
    apt-get install -y --no-install-recommends "$p" || printf 'warning: could not install %s, skipping it\n' "$p" >&2
  done
fi

mkdir -p "$CFG"
cp "$SRC/style-shell.sh" "$CFG/style.sh"
cp "$SRC/style-starship.toml" "$CFG/starship.toml"

strip_block
# Start the block on its own line, without piling up blank lines on re-runs.
if [ -s "$RC" ] && [ -n "$(tail -c 1 "$RC")" ]; then
  printf '\n' >>"$RC"
fi
{
  printf '%s\n' "$BEGIN"
  printf '[ -f "$HOME/.config/claude-termux/style.sh" ] && . "$HOME/.config/claude-termux/style.sh"\n'
  printf '%s\n' "$END"
} >>"$RC"
say "Done. Open a new Debian shell (proot-distro login debian) to see it"
