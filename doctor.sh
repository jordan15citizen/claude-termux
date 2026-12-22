#!/bin/sh
# claude-termux doctor: checks the install and prints the fix for anything wrong.
# Same as `claude-termux doctor`, for when that command is missing or broken.
#
#   curl -fsSL https://raw.githubusercontent.com/jordan15citizen/claude-termux/main/doctor.sh | sh
set -eu

main() {
  if ! command -v python3 >/dev/null 2>&1; then
    printf 'Python is missing, so proot-distro cannot work either.\nFix: pkg install -y proot-distro python, then run the installer again\n' >&2
    exit 1
  fi
  src=$(dirname "$0")
  if ! [ -f "$0" ] || ! [ -d "$src/claude_termux" ]; then
    src=$(mktemp -d "${TMPDIR:-${PREFIX:-}/tmp}/claude-termux.XXXXXX")
    trap 'rm -rf "$src"' EXIT
    trap 'exit 130' INT TERM HUP
    repo="${CLAUDE_TERMUX_REPO:-jordan15citizen/claude-termux}" ref="${CLAUDE_TERMUX_REF:-main}"
    curl -fsSL "https://github.com/$repo/archive/$ref.tar.gz" | tar -xzf - -C "$src" --strip-components=1
  fi
  python3 -IS "$src/claude_termux" doctor
}

main
