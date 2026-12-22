#!/bin/sh
# claude-termux menu: full-screen task picker. $1 is the claude-termux launcher.
set -u
CT="${1:?usage: menu.sh /path/to/claude-termux}"
PREFIX="${PREFIX:-}"
CONF="$PREFIX/etc/claude-termux.conf"
PD_BASE="${PD_BASE:-$PREFIX/var/lib/proot-distro}"
COLORS="${TERMUX_DIR:-${HOME:-}/.termux}/colors.properties"

if ! [ -t 0 ] || ! [ -t 1 ]; then
  printf 'claude-termux: the menu needs a terminal; see claude-termux --help\n' >&2
  exit 1
fi

NL='
'
ESC=$(printf '\033')
CR=$(printf '\r')
CTRL_C=$(printf '\003')
OFF="$ESC[0m" BOLD="$ESC[1m"
if [ -z "${NO_COLOR:-}" ]; then
  ACCENT="$ESC[38;5;173m" DIM="$ESC[90m" GOOD="$ESC[32m" WARN="$ESC[33m" BAD="$ESC[31m"
  BAR="$ESC[1;38;5;16;48;5;173m"
  HAT="$ESC[38;5;160m" FUR="$ESC[97m" BRIM="$ESC[97;48;5;160m"
else
  ACCENT="" DIM="" GOOD="" WARN="" BAD="" BAR="$ESC[7m"
  HAT="" FUR="" BRIM=""
fi
xmas=""
[ "$(date +%m)" != 12 ] || xmas=1

enter() {
  # -icrnl: $(...) would eat the newline that Enter otherwise sends
  stty -icanon -echo -icrnl -isig min 0 time 5
  printf '\033[?1049h\033[?25l\033[?7l\033[?1000h\033[?1006h'
  trap resize WINCH
}

leave() {
  trap - WINCH
  printf '\033[?1006l\033[?1000l\033[?7h\033[?25h\033[?1049l'
  stty "$saved"
}

resize() {
  size=$(stty size)
  rows=${size% *} W=${size#* }
  [ "$rows" -gt 0 ] || rows=24
  bar_end="$ESC[K$OFF"
  if [ "$W" -eq 0 ] || [ "$W" -gt 60 ]; then
    W=60
    bar_end="$ESC[K$ESC[61G$OFF$ESC[K"
  fi
  rule=""
  i=2
  while [ "$i" -lt "$W" ]; do
    rule="$rule─"
    i=$((i + 1))
  done
  redraw=1
}

read_status() {
  pin=$(sed -n 's/^CLAUDE_VERSION=//p' "$CONF" 2>/dev/null | head -n 1)
  installed=$(readlink "$PD_BASE/containers/debian/rootfs/root/.local/bin/claude" ||
    readlink "$PD_BASE/installed-rootfs/debian/root/.local/bin/claude")
  installed=${installed##*/}
  face="• •" mouth=ᴗ
  [ -z "$xmas" ] || face="^ ^"
  case "$installed:$pin" in
    :*) face="x x" mouth=_ claude="$BAD●$OFF not installed" ;;
    *:latest | *:stable) claude="$GOOD●$OFF $installed ${DIM}unlocked$OFF" ;;
    "$pin:$pin") claude="$GOOD●$OFF $installed ${DIM}locked$OFF" ;;
    *) face="• •" mouth=o claude="$WARN●$OFF $installed, pinned to ${pin:-nothing}" ;;
  esac
  theme=$(sed -n 's/^# claude-termux style: //p' "$COLORS" 2>/dev/null)
  memory=$(awk -v on="$ACCENT" -v off="$DIM" -v end="$OFF" '
    { kb[$1] = $2 }
    END {
      total = kb["MemTotal:"]
      if (!total) { print "?"; exit }
      used = total - kb["MemAvailable:"]
      cells = int(10 * used / total + 0.5)
      printf "%s", on
      for (i = 1; i <= 10; i++) printf "%s%s", (i == cells + 1 ? off : ""), (i <= cells ? "━" : "─")
      printf "%s %.1f / %.1f GB", end, used / 1048576, total / 1048576
    }' /proc/meminfo 2>/dev/null)

  here=$(pwd)
  case "$here" in
    "$HOME") here="~" ;;
    "$HOME"/*) here="~/${here#"$HOME"/}" ;;
  esac
}

line() {
  frame="$frame${frame:+$NL}$ESC[K$1"
  y=$((y + 1))
}
card() { line "$DIM│$OFF $1$ESC[${W}G$DIM│$OFF$ESC[K"; }

draw_card() {
  if [ "$W" -ge 46 ]; then
    m1="$ACCENT╭───╮$OFF  " m2="$ACCENT│$OFF$face$ACCENT│$OFF  "
    m3="$ACCENT│$OFF $mouth $ACCENT│$OFF  " m4="$ACCENT╰┬─┬╯$OFF  "
    room=$((W - 20))
  else
    m1="" m2="  " m3="  " m4="  "
    room=$((W - 15))
  fi
  folder=$here cut=""
  while [ ${#folder} -gt "$room" ]; do
    case "$folder" in
      */*) folder=${folder#*/} cut="…/" ;;
      *) break ;;
    esac
  done
  line "$DIM╭$rule╮$OFF"
  if [ -n "$hat" ]; then
    m1="$BRIM▄▄▄▄▄$OFF  "
    card " $HAT▟█▙$FUR●$OFF  ${HAT}Merry$OFF ${GOOD}Christmas!$OFF"
  fi
  card "$m1$ACCENT✻$OFF ${BOLD}claude-termux$OFF$ESC[$((W - ${#version} - 1))G$DIM$version$OFF"
  card "$m2${DIM}Claude$OFF  $claude"
  card "$m3${DIM}Folder$OFF  $cut$folder"
  card "$m4${DIM}Memory$OFF  $memory"
  line "$DIM╰$rule╯$OFF"
}

# drops the card, then the blank lines, then the group names as the screen gets shorter
draw() {
  redraw="" frame="" y=0 hits=" " heads="" gaps=""
  spare=$((rows - count - 3))
  if [ "$spare" -ge $((groups + 5)) ]; then
    hat=""
    if [ -n "$xmas" ] && [ "$W" -ge 46 ] && [ "$spare" -ge $((groups + 6)) ]; then
      hat=1
    fi
    draw_card
    spare=$((spare - 5 - ${hat:-0}))
  else
    line " $ACCENT✻$OFF ${BOLD}claude-termux$OFF $DIM$version$OFF  $claude"
  fi
  [ "$spare" -lt "$groups" ] || heads=1
  [ "$spare" -lt $((groups * 2 + 1)) ] || gaps=1

  room=$((rows - 3)) first=1
  [ "$room" -ge 1 ] || room=1
  [ "$sel" -le "$room" ] || first=$((sel - room + 1))

  n=0
  while IFS='|' read -r id label about; do
    if [ "$id" = "#" ]; then
      [ -z "$gaps" ] || line ""
      [ -z "$heads" ] || line " $ACCENT$label$OFF"
      continue
    fi
    n=$((n + 1))
    if [ "$n" -lt "$first" ] || [ "$n" -ge $((first + room)) ]; then
      continue
    fi
    key=$n
    [ "$n" -ne 10 ] || key=0
    [ "$n" -lt "$count" ] || key=q
    if [ "$n" -eq "$sel" ]; then
      desc=$about
      line "$BAR › $key  $label$bar_end"
    else
      line "   $DIM$key$OFF  $label"
    fi
    hits="$hits$y:$n "
  done <<ITEMS
$items
ITEMS
  [ -z "$gaps" ] || line ""
  line " $desc"
  line " ${DIM}tap, press a number, or ↑↓ and Enter$OFF"
  printf '\033[H%s\033[J' "$frame"
}

move() {
  sel=$((sel + $1))
  [ "$sel" -ge 1 ] || sel=$count
  [ "$sel" -le "$count" ] || sel=1
  redraw=1
}

choose() { sel=$1 chosen=1; }

# $1 is "m0;column;row" for a finished tap, "M64;..." or "M65;..." for a swipe
mouse() {
  row=${1##*;}
  case "$1" in
    m0\;*)
      case "$hits" in
        *" $row:"*)
          hit=${hits#*" $row:"}
          choose "${hit%% *}"
          ;;
      esac
      ;;
    M64\;*) [ "$sel" -eq 1 ] || move -1 ;;
    M65\;*) [ "$sel" -eq "$count" ] || move 1 ;;
  esac
}

# menu ITEMS [SELECTED] sets sel and pick. ITEMS lines are "id|label|about" or "#|group";
# the last item is the way out.
menu() {
  items=$1 sel=${2:-1} chosen="" pick=""
  count=$(printf '%s\n' "$items" | grep -vc '^#')
  groups=$(printf '%s\n' "$items" | grep -c '^#')
  resize
  while [ -z "$chosen" ]; do
    [ -z "$redraw" ] || draw
    # comes back empty every 0.5s, so the WINCH trap gets to run
    keys=$(dd bs=4096 count=1 2>/dev/null)
    while [ -n "$keys" ] && [ -z "$chosen" ]; do
      case "$keys" in
        "$ESC[<"*[Mm]*)
          keys=${keys#"$ESC[<"}
          event=${keys%%[Mm]*}
          keys=${keys#"$event"}
          mouse "${keys%"${keys#?}"}$event"
          ;;
        "$ESC"[[O]A*)
          move -1
          keys=${keys#??}
          ;;
        "$ESC"[[O]B*)
          move 1
          keys=${keys#??}
          ;;
        q* | "$CTRL_C"* | "$ESC") choose "$count" ;;
        "$ESC"*) keys="" ;;
        k*) move -1 ;;
        j*) move 1 ;;
        "$CR"* | " "*) chosen=1 ;;
        [0-9]*)
          i=${keys%"${keys#?}"}
          [ "$i" -ne 0 ] || i=10
          [ "$i" -ge "$count" ] || choose "$i"
          ;;
      esac
      keys=${keys#?}
    done
  done
  pick=$(printf '%s\n' "$items" | grep -v '^#' | sed -n "${sel}s/|.*//p")
}

run() {
  leave
  trap : INT
  "$CT" "$@"
  # less already waited for a key
  if [ "$1" != --changelog ] || ! command -v less >/dev/null 2>&1; then
    printf '\n%sPress Enter to go back to the menu.%s ' "$DIM" "$OFF"
    read -r _
  fi
  trap - INT
  read_status
  enter
}

used() { [ "$theme" != "$1" ] || printf ' (in use)'; }

style_menu() {
  sel=1
  while menu "#|Look
all|Everything|Prompt, tools and dark colours
mocha|Catppuccin Mocha$(used catppuccin-mocha)|Dark blue-grey, soft colours
amoled|AMOLED black$(used amoled)|True black, same soft colours
undo|Undo all styling|Back to how Termux looked before
back|Back|Return to the main menu" "$sel"; do
    case "$pick" in
      all) run style all ;;
      mocha) run style theme ;;
      amoled) run style theme amoled ;;
      undo) run style undo ;;
      *) return ;;
    esac
  done
}

version_menu() {
  sel=1
  while menu "#|Claude Code version
new|Check for a newer one|Compares your version with npm
lock|Lock|Stay on the version you have
unlock|Unlock|Get the newest, update by itself
back|Back|Return to the main menu" "$sel"; do
    case "$pick" in
      new) run new-version ;;
      lock) run lock-pin ;;
      unlock) run unlock-pin ;;
      *) return ;;
    esac
  done
}

version=$("$CT" --version | sed -n '1s/.* //p')
saved=$(stty -g)
trap leave EXIT
trap 'exit 1' HUP TERM
read_status
enter

at=1
while menu "#|Claude Code
here|Start Claude Code|Opens Claude in this folder
version|Claude Code version|Check for a newer one, lock or unlock
#|Health
doctor|Check my install|Tests every part, prints any fix
device|Check my phone|Memory, storage, chip and network
fix|Fix problems|Checks, then reinstalls if broken
clean|Free up space|Clears downloads you no longer need
#|Look
style|Prettier terminal|Colours, prompt and nicer tools
#|claude-termux
update|Update|Gets the newest claude-termux
news|What's new|Changes in each release
uninstall|Uninstall|Asks first
quit|Quit|Back to the shell" "$at"; do
  at=$sel
  case "$pick" in
    here) run here ;;
    version) version_menu ;;
    doctor | device | fix | clean) run "$pick" ;;
    style) style_menu ;;
    news) run --changelog ;;
    update)
      run update
      leave
      exec sh "$0" "$CT"
      ;;
    uninstall)
      menu "#|Uninstall claude-termux?
keep|Keep it|Nothing is removed
uninstall|Uninstall|Removes it; asks about Debian
back|Back|Return to the main menu"
      if [ "$pick" = uninstall ]; then
        leave
        trap - EXIT
        "$CT" uninstall
        exit 0
      fi
      ;;
    *) exit 0 ;;
  esac
done
