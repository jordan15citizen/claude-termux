#!/bin/sh
# Tests claude-termux and writes logs/:
#   test.log    every check with its full output
#   error.log   only the checks that failed (empty when all passed)
#   device.log  your real install and phone (read-only; only inside Termux)
#
# The commands run in a temporary folder with fake pkg, apt-get, curl and proot-distro,
# so your install, Debian and settings are not touched. Exit status: 1 if a check failed.
set -u
CHECKOUT=$(cd "$(dirname "$0")" && pwd)
. "$CHECKOUT/lib/ui.sh"
LOGS="$CHECKOUT/logs"
mkdir -p "$LOGS" || die "cannot write to $LOGS"
BOX=$(mktemp -d "${TMPDIR:-/tmp}/claude-termux-test.XXXXXX") || exit 1
trap 'rm -rf "$BOX"' EXIT
trap 'exit 130' INT TERM HUP

VERSION=$(cat "$CHECKOUT/VERSION")
PIN=$(sed -n 's/^DEFAULT_VERSION="\(.*\)"$/\1/p' "$CHECKOUT/install.sh")
OLD=2.1.340 NEWEST=9.9.9
F="$BOX/com.termux" CALLS="$BOX/calls"
CT="$F/bin/claude-termux" CONF="$F/etc/claude-termux.conf"
VERSIONS="$F/debian/.local/share/claude/versions"
SH=$(command -v sh)

mkdir -p "$BOX/stub" "$F/bin" "$F/etc" "$F/tmp" "$F/home" "$F/debian" "$F/cache/apt/archives" "$F/debcache"
ln -s "$SH" "$F/bin/sh"

stub() {
  {
    printf '#!%s\nprintf "%%s\\n" "%s $*" >>"%s"\n' "$SH" "$1" "$CALLS"
    cat
  } >"$BOX/stub/$1"
  chmod +x "$BOX/stub/$1"
}
stub uname <<'STUB'
echo aarch64
STUB
stub dpkg </dev/null
stub apt-get </dev/null
stub termux-reload-settings </dev/null
stub pkg <<'STUB'
[ "$1" != clean ] || rm -f "$PREFIX"/cache/apt/archives/*
STUB
stub curl <<'STUB'
out=""
for a in "$@"; do
  [ "$out" != next ] || out=$a
  [ "$a" != -o ] || out=next
done
case "$*" in
  *dist-tags*) echo "{\"stable\":\"$OLD\",\"latest\":\"$NEWEST\"}" ;;
  *claude.ai/install.sh*) cp "$BOX/claude-installer" "$out" ;;
  *raw.githubusercontent.com*) printf 'CLAUDE_TERMUX_VERSION="%s"\nexec sh "%s/install.sh"\n' "$REMOTE" "$CHECKOUT" >"$out" ;;
  *) exit 22 ;;
esac
STUB
# runs the command here, with /mnt and /root pointing into the box
stub proot-distro <<'STUB'
case "$1" in
  list) [ ! -e "$PREFIX/has-debian" ] || echo debian; exit ;;
  install) touch "$PREFIX/has-debian"; exit ;;
  remove) rm "$PREFIX/has-debian"; exit ;;
esac
mnt=""
while [ "$1" != -- ]; do
  [ "$1" != --bind ] || mnt=${2%:*}
  shift
done
shift
n=$#
while [ "$n" -gt 0 ]; do
  a=$(printf '%s' "$1" | sed -e "s#/var/cache/apt/archives#$PREFIX/debcache#g" -e "s#^/mnt/#$mnt/#" -e "s#^/root/#$PREFIX/debian/#" -e "s# /root/# $PREFIX/debian/#g" -e "s#(readlink /root/#(readlink $PREFIX/debian/#")
  shift
  set -- "$@" "$a"
  n=$((n - 1))
done
HOME="$PREFIX/debian" STYLE_SRC="$mnt" exec "$@"
STUB
cat >"$BOX/claude-installer" <<'STUB'
v=${1:-$NEWEST}
mkdir -p "$HOME/.local/bin" "$HOME/.local/share/claude/versions"
printf '#!%s\necho "%s (Claude Code)"\n' "$(command -v sh)" "$v" >"$HOME/.local/share/claude/versions/$v"
chmod +x "$HOME/.local/share/claude/versions/$v"
ln -sf "$HOME/.local/share/claude/versions/$v" "$HOME/.local/bin/claude"
STUB

# setsid: without a terminal, uninstall.sh reads its answers from stdin
box() (
  unset CLAUDE_VERSION CLAUDE_FORCE CLAUDE_TERMUX_REF CLAUDE_TERMUX_REPO CLAUDE_TERMUX_KEEP_PIN CLAUDE_INSTALL_URL
  unset PD_BASE TERMUX_DIR STYLE_SKIP_PKG STYLE_SKIP_APT
  export PREFIX="$F" HOME="$F/home" TMPDIR="$F/tmp" PATH="$BOX/stub:$F/bin:$PATH"
  export BOX CHECKOUT OLD NEWEST REMOTE="${REMOTE:-$VERSION}"
  : >"$CALLS"
  exec setsid -w "$@"
)

# set -e ignores a failing "! command"
fails() { if "$@"; then return 1; fi; }

syntax() {
  for f in "$CHECKOUT"/*.sh "$CHECKOUT"/lib/*.sh; do sh -n "$f"; done
  for f in "$CHECKOUT"/lib/*.in; do sed 's/@[A-Z]*@/x/g' "$f" | sh -n; done
}
versions_match() {
  grep -qx "CLAUDE_TERMUX_VERSION=\"$VERSION\"" "$CHECKOUT/install.sh"
  grep -q "^## \[$VERSION\]" "$CHECKOUT/CHANGELOG.md"
}
fresh_install() {
  box sh "$CHECKOUT/install.sh"
  grep -qx "CLAUDE_VERSION=$PIN" "$CONF"
  grep -q DISABLE_AUTOUPDATER=1 "$F/bin/claude"
  [ "$(readlink "$F/bin/claux")" = claude-termux ]
  [ "$(box "$F/bin/claude" --version)" = "$PIN (Claude Code)" ]
}
install_again() {
  box sh "$CHECKOUT/install.sh"
  fails grep claude.ai/install.sh "$CALLS"
}
help() {
  box "$CT" --help | grep lock-pin
  box "$F/bin/claux" -v | grep "$VERSION"
}
unknown_command() {
  rc=0
  box "$CT" nonsense || rc=$?
  [ "$rc" -eq 2 ]
}
changelog() {
  box "$CT" --changelog | cmp - "$CHECKOUT/CHANGELOG.md"
  awk -v width=48 -f "$CHECKOUT/lib/markdown.awk" "$CHECKOUT/CHANGELOG.md" >"$BOX/rendered"
  grep "$VERSION" "$BOX/rendered"
  fails grep '`' "$BOX/rendered"
}
menu_needs_terminal() { fails box "$CT" menu </dev/null; }
doctor() {
  box "$CT" doctor >"$BOX/doctor"
  cat "$BOX/doctor"
  grep "✻ .*ed for [0-9]*s \[Action - Doctor\]" "$BOX/doctor"
}
new_version() { box "$CT" new-version | grep "$NEWEST"; }
update_same_version() {
  box "$CT" update | grep "Newest already"
  fails grep proot-distro "$CALLS"
}
lock_survives_update() {
  box "$CT" lock-pin "$OLD"
  REMOTE=99.0.0 box "$CT" update
  grep -qx "CLAUDE_VERSION=$OLD" "$CONF"
  grep -q DISABLE_AUTOUPDATER=1 "$F/bin/claude"
}
failure_message() {
  fails box "$CT" style nonsense 2>"$BOX/failure"
  cat "$BOX/failure"
  grep "Burnt after [0-9]*s \[Action - Style\]" "$BOX/failure"
}
lock_rejects_junk() {
  fails box "$CT" lock-pin latest
  fails box "$CT" lock-pin 1.2
  grep -qx "CLAUDE_VERSION=$OLD" "$CONF"
}
unlock() {
  box "$CT" unlock-pin
  grep -qx CLAUDE_VERSION=latest "$CONF"
  fails grep DISABLE_AUTOUPDATER "$F/bin/claude"
  box "$CT" unlock-pin
  fails grep claude.ai/install.sh "$CALLS"
}
clean_asks_per_version() {
  echo x >"$F/cache/apt/archives/a.deb"
  mkdir "$F/tmp/claude-termux.Ab12Cd" "$F/tmp/other"
  ls "$VERSIONS"
  printf 'yes\n\n' | box "$CT" clean
  [ ! -e "$VERSIONS/$OLD" ]
  [ -e "$VERSIONS/$PIN" ]
  [ -e "$VERSIONS/$NEWEST" ]
  [ ! -e "$F/cache/apt/archives/a.deb" ]
  [ ! -e "$F/tmp/claude-termux.Ab12Cd" ]
  [ -e "$F/tmp/other" ]
}
style_and_undo() {
  echo 'alias mine=1' >"$F/home/.bashrc"
  box "$CT" style
  box "$CT" style theme amoled
  grep 'background=#000000' "$F/home/.termux/colors.properties"
  grep 'claude-termux style' "$F/home/.bashrc"
  box "$CT" style undo
  [ ! -e "$F/home/.termux/colors.properties" ]
  [ "$(cat "$F/home/.bashrc")" = 'alias mine=1' ]
}
uninstall() {
  printf 'no\n' | box "$CT" uninstall
  [ -e "$F/has-debian" ]
  [ "$(ls "$F/bin")" = sh ]
  [ ! -e "$CONF" ]
}

device_report() {
  printf 'claude-termux repo %s, screen %s\n' "$VERSION" "$(stty size </dev/tty 2>/dev/null)"
  for c in sh awk stty less proot-distro; do printf '%s: %s\n' "$c" "$(command -v "$c" || echo missing)"; done
  for a in --version device new-version; do claude-termux "$a"; done
}

PASSED=0 FAILED=0
# check NAME LOG COMMAND...
check() {
  name=$1 log=$2
  shift 2
  waiting "$name"
  t=$(date +%s)
  (
    set -ex
    "$@"
  ) >"$BOX/out" 2>&1 </dev/null
  rc=$?
  t=$(($(date +%s) - t))
  if [ "$rc" -eq 0 ]; then
    PASSED=$((PASSED + 1))
    ok "$name" "Passed"
    state=ok
  else
    FAILED=$((FAILED + 1))
    bad "$name" "Failed"
    state="FAILED (exit $rc)"
  fi
  { printf '\n=== %s: %s, %ss\n' "$name" "$state" "$t" && cat "$BOX/out"; } >"$BOX/entry"
  cat "$BOX/entry" >>"$log"
  [ "$rc" -eq 0 ] || cat "$BOX/entry" >>"$LOGS/error.log"
}
skip() {
  note=$1
  warn "Skipped" "$note"
  printf '\n=== skipped: %s\n' "$note" >>"$LOGS/test.log"
}

block "Tests"
printf 'claude-termux %s, %s\n' "$VERSION" "$(date)" >"$LOGS/test.log"
: >"$LOGS/error.log"
rm -f "$LOGS/device.log"

T="$LOGS/test.log"
check "Script syntax" "$T" syntax
if command -v shellcheck >/dev/null 2>&1; then
  check "shellcheck" "$T" shellcheck -s sh "$CHECKOUT"/*.sh "$CHECKOUT"/lib/*.sh
else
  skip "shellcheck is not installed (pkg install shellcheck)"
fi
check "Version numbers match" "$T" versions_match
check "Fresh install" "$T" fresh_install
check "Install again skips the download" "$T" install_again
check "Help and version" "$T" help
check "Unknown command" "$T" unknown_command
check "Changelog" "$T" changelog
check "Menu refuses to run without a terminal" "$T" menu_needs_terminal
check "Doctor" "$T" doctor
check "Failure message" "$T" failure_message
check "New version lookup" "$T" new_version
check "Update skips the same version" "$T" update_same_version
check "Locked version survives an update" "$T" lock_survives_update
check "lock-pin rejects bad versions" "$T" lock_rejects_junk
check "Unlock, then skip when newest" "$T" unlock
check "Clean asks for each version" "$T" clean_asks_per_version
check "Style and undo" "$T" style_and_undo
check "Uninstall" "$T" uninstall

if [ -x "${PREFIX:-}/bin/claude-termux" ]; then
  block "This Phone"
  D="$LOGS/device.log"
  check "Real install (doctor)" "$D" claude-termux doctor
  check "Phone and versions" "$D" device_report
else
  skip "claude-termux is not installed here, so no device.log"
fi

colour=$C_OK
[ "$FAILED" -eq 0 ] || colour=$C_BAD
block "$PASSED Passed, $FAILED Failed" "$colour"
info "Logs" "$LOGS"
[ "$FAILED" -eq 0 ]
