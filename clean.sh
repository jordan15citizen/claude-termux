#!/bin/sh
# claude-termux clean: free space by removing what can be downloaded again: package
# downloads (Termux and Debian), files left by an interrupted claude-termux command and,
# only if you type "yes" for each one, older Claude Code versions. Logins and settings are not touched.
set -eu

PREFIX="${PREFIX:-}"
DISTRO="debian"
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/lib/ui.sh"

case "$PREFIX" in
  *com.termux*) ;;
  *) die "run this inside Termux." ;;
esac

in_debian() { proot-distro login "$DISTRO" -- "$@" </dev/null 2>/dev/null; }
size_kb() { du -sk "$1" 2>/dev/null | awk '{ n = $1 } END { print n + 0 }'; }
mb() { printf '%s MB' "$((($1 + 512) / 1024))"; }

title "Free up space"
freed=0

cache="${PREFIX%/files/usr}/cache/apt/archives"
waiting "Clearing Termux package downloads"
kb=$(size_kb "$cache")
if pkg clean </dev/null >/dev/null 2>&1; then
  kb=$((kb - $(size_kb "$cache")))
  freed=$((freed + kb))
  ok "Termux package downloads: $(mb "$kb")"
else
  warn "Could not clear Termux package downloads. Run: pkg clean"
fi

waiting "Clearing Debian package downloads"
if kb=$(in_debian sh -c 'du -sk /var/cache/apt/archives | cut -f 1; apt-get clean >/dev/null'); then
  freed=$((freed + kb))
  ok "Debian package downloads: $(mb "$kb")"
else
  warn "Could not clear Debian package downloads. Run: claude-termux doctor"
fi

for f in "${TMPDIR:-$PREFIX/tmp}"/claude-termux.?????? "${TMPDIR:-$PREFIX/tmp}"/claude-termux-update.?????? \
  "${TMPDIR:-$PREFIX/tmp}"/claude-termux-style.?????? "${TMPDIR:-$PREFIX/tmp}"/claude-termux-rc.??????; do
  [ -e "$f" ] || continue
  kb=$(size_kb "$f")
  rm -rf "$f"
  freed=$((freed + kb))
  ok "Leftover ${f##*/}: $(mb "$kb")"
done

waiting "Looking for older Claude Code versions"
# prints "KB VERSION" for every version the claude link does not point to
old=$(in_debian sh -c '
  cd /root/.local/share/claude/versions || exit
  keep=$(readlink /root/.local/bin/claude) && keep=${keep##*/} && [ -f "$keep" ] || exit
  for v in [0-9]*; do [ "$v" = "$keep" ] || du -sk "$v"; done') || old=""
[ -n "$old" ] || ok "No older Claude Code versions to remove"
# shellcheck disable=SC2086
set -- $old
while [ "$#" -gt 0 ]; do
  kb=$1 v=$2
  shift 2
  warn "Claude Code $v ($(mb "$kb")) is not in use. Keep it if you may need to go back to it."
  printf '    Type "yes" to remove, Enter to keep.\n    %s›%s ' "$C_ACC" "$C_OFF"
  read -r answer || answer=""
  if [ "$answer" != yes ]; then
    ok "Kept Claude Code $v"
  elif in_debian rm -f "/root/.local/share/claude/versions/$v"; then
    freed=$((freed + kb))
    ok "Removed Claude Code $v"
  else
    warn "Could not remove Claude Code $v"
  fi
done

printf '\n  %sFreed %s%s\n' "$C_OK" "$(mb "$freed")" "$C_OFF"
