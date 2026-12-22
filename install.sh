#!/bin/sh
# claude-termux installer: Claude Code on Android via Termux + proot-distro (Debian).
#
#   curl -fsSL https://raw.githubusercontent.com/jordan15citizen/claude-termux/main/install.sh | sh
#   CLAUDE_VERSION=latest sh install.sh      # do not pin
#
# Environment:
#   CLAUDE_VERSION       X.Y.Z | latest | stable   (default: pinned, see claude_termux/install.py)
#   CLAUDE_FORCE         non-empty => reinstall Claude Code even if version matches
#   CLAUDE_TERMUX_REPO   owner/name used when this script is piped (no local checkout)
#   CLAUDE_TERMUX_REF    branch or tag for that download (default: main)
#
# This part only gets Python and the program; claude_termux/install.py does the rest.
set -eu

# Keep in step with the VERSION file and CHANGELOG.md; `claude-termux update` reads this line.
CLAUDE_TERMUX_VERSION="0.11.0"

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

# a function, so sh has read all of a piped script before pkg can read stdin
main() {
  case "${PREFIX:-}" in
    *com.termux*) ;;
    *) die "this must run inside Termux (\$PREFIX does not contain com.termux). Install Termux from F-Droid or GitHub, not the Play Store." ;;
  esac
  case "$(uname -m)" in
    aarch64 | arm64) ;;
    *) die "unsupported architecture '$(uname -m)'; only aarch64 is supported." ;;
  esac
  export CLAUDE_TERMUX_BEGAN="${CLAUDE_TERMUX_BEGAN:-$(date +%s)}"

  if ! command -v python3 >/dev/null 2>&1; then
    # proot-distro needs Python anyway
    pkg install -y proot-distro python || die "could not install proot-distro and python (try: pkg update)"
  fi

  src=$(dirname "$0")
  if ! [ -f "$0" ] || ! [ -d "$src/claude_termux" ]; then
    repo="${CLAUDE_TERMUX_REPO:-jordan15citizen/claude-termux}" ref="${CLAUDE_TERMUX_REF:-main}"
    printf 'Downloading claude-termux %s from github.com/%s (%s)\n' "$CLAUDE_TERMUX_VERSION" "$repo" "$ref"
    src=$(mktemp -d "${TMPDIR:-$PREFIX/tmp}/claude-termux.XXXXXX")
    trap 'rm -rf "$src"' EXIT
    trap 'exit 130' INT TERM HUP
    curl -fsSL -o "$src/src.tgz" "https://github.com/$repo/archive/$ref.tar.gz" ||
      die "could not download github.com/$repo"
    tar -xzf "$src/src.tgz" -C "$src" --strip-components=1 || die "could not unpack the download"
  fi
  python3 -IS "$src/claude_termux" install
}

main
