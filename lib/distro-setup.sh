#!/bin/sh
# claude-termux: in-distro setup. Runs INSIDE proot Debian (as root), bound at
# /mnt by install.sh. Idempotent: safe to run repeatedly.
#
# Environment:
#   CLAUDE_VERSION      latest | stable | X.Y.Z   (default: latest)
#   CLAUDE_FORCE        non-empty => reinstall even if the version matches
#   CLAUDE_INSTALL_URL  override installer URL (for tests only)
set -eu

CLAUDE_VERSION="${CLAUDE_VERSION:-latest}"
INSTALL_URL="${CLAUDE_INSTALL_URL:-https://claude.ai/install.sh}"
HERE=$(cd "$(dirname "$0")" && pwd)
CLAUDE_BIN="${HOME}/.local/bin/claude"

. "$HERE/ui.sh"

# Only touch apt when a package is missing (no update/upgrade otherwise).
missing=""
for p in curl ca-certificates git ripgrep; do
  dpkg -s "$p" >/dev/null 2>&1 || missing="$missing $p"
done
if [ -n "$missing" ]; then
  export DEBIAN_FRONTEND=noninteractive
  busy "Updating Debian's package list" apt-get update -y || exit 1
  # shellcheck disable=SC2086
  busy "Installing Debian packages:$missing" apt-get install -y --no-install-recommends $missing || exit 1
else
  ok "Debian packages already there"
fi

installed=""
waiting "Looking for Claude Code"
if [ -x "$CLAUDE_BIN" ]; then
  installed=$("$CLAUDE_BIN" --version 2>/dev/null | sed -n 's/^\([0-9][0-9.]*\).*/\1/p' | head -n 1) || installed=""
fi

want=$CLAUDE_VERSION
case "$CLAUDE_VERSION" in
  latest | stable)
    waiting "Asking npm for the $CLAUDE_VERSION version"
    # no answer leaves want empty, so the official installer decides
    want=$(curl -fsSL -m 15 "https://registry.npmjs.org/-/package/@anthropic-ai/claude-code/dist-tags" |
      sed -n "s/.*\"$CLAUDE_VERSION\":\"\([0-9.]*\)\".*/\1/p") || want=""
    ;;
esac

if [ -z "$installed" ] || [ "$installed" != "$want" ] || [ -n "${CLAUDE_FORCE:-}" ]; then
  tmp=$(mktemp)
  trap 'rm -f "$tmp"' EXIT
  trap 'exit 130' INT TERM HUP
  # Download first, then run: a failed download must not be piped into bash.
  waiting "Downloading the official Claude installer"
  curl -fsSL -o "$tmp" "$INSTALL_URL" || die "could not download $INSTALL_URL"
  case "$CLAUDE_VERSION" in
    latest) set -- ;;
    *) set -- "$CLAUDE_VERSION" ;;
  esac
  busy "Installing Claude Code $CLAUDE_VERSION (official installer)" bash "$tmp" "$@" || exit 1
else
  ok "Claude Code is already on $installed, skipping"
fi

# Patch hooks: one fix per file, run in name order. See CONTRIBUTING.md.
if [ -d "$HERE/patches.d" ]; then
  for p in "$HERE"/patches.d/*.sh; do
    [ -f "$p" ] || continue
    busy "Applying patch $(basename "$p")" sh "$p" || exit 1
  done
fi

if [ -x "$CLAUDE_BIN" ]; then
  waiting "Starting Claude Code once"
  ok "Claude Code answers: $("$CLAUDE_BIN" --version 2>&1 | head -n 1)"
else
  die "$CLAUDE_BIN missing after install"
fi
