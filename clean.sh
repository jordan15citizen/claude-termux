#!/bin/sh
# claude-termux clean: free space by removing what can be downloaded again: package
# downloads (Termux and Debian), files left by an interrupted claude-termux command and,
# only if you type "yes" for each one, older Claude Code versions. Logins and settings are not touched.
set -eu

PREFIX="${PREFIX:-}"
DISTRO="debian"
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/lib/ui.sh"
ACTION=Clean

case "$PREFIX" in
  *com.termux*) ;;
  *) die "run this inside Termux." ;;
esac

in_debian() { proot-distro login "$DISTRO" -- "$@" </dev/null 2>/dev/null; }
size_kb() { du -sk "$1" 2>/dev/null | awk '{ n = $1 } END { print n + 0 }'; }
mb() { printf '%s MB' "$((($1 + 512) / 1024))"; }

block "Free Up Space"
freed=0

cache="${PREFIX%/files/usr}/cache/apt/archives"
waiting "Clearing Termux package downloads"
kb=$(size_kb "$cache")
if pkg clean </dev/null >/dev/null 2>&1; then
  kb=$((kb - $(size_kb "$cache")))
  freed=$((freed + kb))
  ok "Termux Packages" "$(mb "$kb") cleared"
else
  warn "Termux Packages" "Not cleared" "Run: pkg clean"
fi

waiting "Clearing Debian package downloads"
if kb=$(in_debian sh -c 'du -sk /var/cache/apt/archives | cut -f 1; apt-get clean >/dev/null'); then
  freed=$((freed + kb))
  ok "Debian Packages" "$(mb "$kb") cleared"
else
  warn "Debian Packages" "Not cleared" "Run: claude-termux doctor"
fi

for f in "${TMPDIR:-$PREFIX/tmp}"/claude-termux.?????? "${TMPDIR:-$PREFIX/tmp}"/claude-termux-update.?????? \
  "${TMPDIR:-$PREFIX/tmp}"/claude-termux-style.?????? "${TMPDIR:-$PREFIX/tmp}"/claude-termux-rc.??????; do
  [ -e "$f" ] || continue
  kb=$(size_kb "$f")
  rm -rf "$f"
  freed=$((freed + kb))
  ok "${f##*/}" "$(mb "$kb") cleared"
done

waiting "Looking for older Claude Code versions"
# prints "KB VERSION" for every version the claude link does not point to
old=$(in_debian sh -c '
  cd /root/.local/share/claude/versions || exit
  keep=$(readlink /root/.local/bin/claude) && keep=${keep##*/} && [ -f "$keep" ] || exit
  for v in [0-9]*; do [ "$v" = "$keep" ] || du -sk "$v"; done') || old=""
[ -n "$old" ] || ok "Older Claude Code" "None"
# shellcheck disable=SC2086
set -- $old
while [ "$#" -gt 0 ]; do
  kb=$1 v=$2
  shift 2
  block "Remove Claude Code $v?" "$C_WARN"
  info "Size" "$(mb "$kb")"
  info "In Use" "No"
  info "Keep It" "If you may need to go back to it"
  printf '     Type "yes" to remove, Enter to keep\n     %s›%s ' "$C_ACC" "$C_OFF"
  asked=$(date +%s)
  read -r answer || answer=""
  began=$((began + $(date +%s) - asked))
  if [ "$answer" != yes ]; then
    ok "Claude Code $v" "Kept"
  elif in_debian rm -f "/root/.local/share/claude/versions/$v"; then
    freed=$((freed + kb))
    ok "Claude Code $v" "Removed"
  else
    warn "Claude Code $v" "Could not remove it"
  fi
done

success "The kitchen is clean, $(mb "$freed") freed"
