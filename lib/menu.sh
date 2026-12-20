#!/bin/sh
# claude-termux menu: pick a task from a dialog menu. $1 is the claude-termux launcher.
set -u
CT="${1:?usage: menu.sh /path/to/claude-termux}"
CONF="${PREFIX:-}/etc/claude-termux.conf"

command -v dialog >/dev/null 2>&1 || {
  printf 'claude-termux: dialog is missing. Run: pkg install dialog\n' >&2
  exit 1
}

pick() {
  title="$1"
  shift
  dialog --output-fd 1 --no-shadow --cancel-label "${BACK:-Quit}" --title "$title" --menu "" 0 0 0 "$@"
}

run() {
  clear
  "$CT" "$@"
  printf '\nPress Enter to go back to the menu. '
  read -r _
}

style_menu() {
  while a=$(BACK=Back pick "Prettier terminal" \
    1 "Everything (prompt, tools, theme)" \
    2 "Catppuccin Mocha colours" \
    3 "AMOLED black colours" \
    4 "Undo all styling"); do
    case "$a" in
      1) run style all ;;
      2) run style theme ;;
      3) run style theme amoled ;;
      4) run style undo ;;
    esac
  done
}

while pin=$(sed -n 's/^CLAUDE_VERSION=//p' "$CONF" 2>/dev/null | head -n 1) &&
  a=$(pick "claude-termux (Claude Code: ${pin:-unknown})" \
    1 "Start Claude Code in this folder" \
    2 "Check my install" \
    3 "Check my phone" \
    4 "Fix problems" \
    5 "Prettier terminal" \
    6 "Is there a newer Claude Code?" \
    7 "Update claude-termux" \
    8 "Uninstall" \
    9 "What's new"); do
  case "$a" in
    1) run here ;;
    2) run doctor ;;
    3) run device ;;
    4) run fix ;;
    5) style_menu ;;
    6) run new-version ;;
    7)
      clear
      "$CT" update
      printf '\nRun claude-termux again to use the new version.\n'
      exit 0
      ;;
    8)
      clear
      "$CT" uninstall
      exit 0
      ;;
    9) run --changelog ;;
  esac
done
clear
