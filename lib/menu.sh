#!/bin/sh
# claude-termux menu: pick a task with gum. $1 is the claude-termux launcher.
set -u
CT="${1:?usage: menu.sh /path/to/claude-termux}"
CONF="${PREFIX:-}/etc/claude-termux.conf"

command -v gum >/dev/null 2>&1 || {
  printf 'claude-termux: gum is missing. Run: pkg install gum\n' >&2
  exit 1
}

export GUM_CHOOSE_CURSOR="› " GUM_CHOOSE_HEIGHT=14
export GUM_CHOOSE_HEADER_FOREGROUND=6 GUM_CHOOSE_CURSOR_FOREGROUND=6 GUM_CHOOSE_SELECTED_FOREGROUND=6

run() {
  clear
  "$CT" "$@"
  printf '\nPress Enter to go back to the menu. '
  read -r _
}

style_menu() {
  while a=$(gum choose --header "Prettier terminal" \
    "Everything (prompt, tools, theme)" \
    "Catppuccin Mocha colours" \
    "AMOLED black colours" \
    "Undo all styling" \
    "Back"); do
    case "$a" in
      Everything*) run style all ;;
      Catppuccin*) run style theme ;;
      AMOLED*) run style theme amoled ;;
      Undo*) run style undo ;;
      *) return ;;
    esac
  done
}

while pin=$(sed -n 's/^CLAUDE_VERSION=//p' "$CONF" 2>/dev/null | head -n 1) &&
  a=$(gum choose --header "claude-termux  (Claude Code: ${pin:-unknown})" \
    "Start Claude Code in this folder" \
    "Check my install" \
    "Check my phone" \
    "Fix problems" \
    "Prettier terminal" \
    "Is there a newer Claude Code?" \
    "Update claude-termux" \
    "Uninstall" \
    "What's new" \
    "Quit"); do
  case "$a" in
    Start*) run here ;;
    "Check my install") run doctor ;;
    "Check my phone") run device ;;
    Fix*) run fix ;;
    Prettier*) style_menu ;;
    Is*) run new-version ;;
    Update*)
      clear
      "$CT" update
      printf '\nRun claude-termux again to use the new version.\n'
      exit 0
      ;;
    Uninstall)
      clear
      "$CT" uninstall
      exit 0
      ;;
    What*) run --changelog ;;
    *) break ;;
  esac
done
clear
