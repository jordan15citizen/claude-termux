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

say() { printf '==> %s\n' "$*"; }

# Only touch apt when a package is missing (no update/upgrade otherwise).
missing=""
for p in curl ca-certificates git ripgrep; do
  dpkg -s "$p" >/dev/null 2>&1 || missing="$missing $p"
done
if [ -n "$missing" ]; then
  say "Installing Debian packages:$missing"
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  # shellcheck disable=SC2086
  apt-get install -y --no-install-recommends $missing
else
  say "Debian packages already present (curl ca-certificates git ripgrep); skipping apt"
fi

installed=""
if [ -x "$CLAUDE_BIN" ]; then
  installed=$("$CLAUDE_BIN" --version 2>/dev/null | sed -n 's/^\([0-9][0-9.]*\).*/\1/p' | head -n 1) || installed=""
fi

need=1
case "$CLAUDE_VERSION" in
  latest | stable) need=1 ;;
  *)
    if [ "$installed" = "$CLAUDE_VERSION" ] && [ -z "${CLAUDE_FORCE:-}" ]; then
      need=0
    fi
    ;;
esac

if [ "$need" -eq 1 ]; then
  say "Installing Claude Code ($CLAUDE_VERSION) with the official installer"
  tmp=$(mktemp)
  trap 'rm -f "$tmp"' EXIT INT TERM HUP
  # Download first, then run: a failed download must not be piped into bash.
  curl -fsSL -o "$tmp" "$INSTALL_URL"
  case "$CLAUDE_VERSION" in
    latest) bash "$tmp" ;;
    *) bash "$tmp" "$CLAUDE_VERSION" ;;
  esac
else
  say "Claude Code $installed already installed, skipping (set CLAUDE_FORCE=1 to reinstall)"
fi

# Patch hooks: one fix per file, run in name order. See CONTRIBUTING.md.
if [ -d "$HERE/patches.d" ]; then
  for p in "$HERE"/patches.d/*.sh; do
    [ -f "$p" ] || continue
    say "Applying patch $(basename "$p")"
    sh "$p"
  done
fi

if [ -x "$CLAUDE_BIN" ]; then
  say "Installed: $("$CLAUDE_BIN" --version 2>&1 | head -n 1)"
else
  printf 'error: %s missing after install\n' "$CLAUDE_BIN" >&2
  exit 1
fi
