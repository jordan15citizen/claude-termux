# Output helpers, sourced by install.sh, style.sh, the launcher and the scripts that run in Debian.
UI_COLS="" UI_CLR="" corner=" "
if [ -t 1 ]; then
  { UI_COLS=$(stty size <&3 2>/dev/null); } 3>&1
  UI_COLS=${UI_COLS#* }
  [ "${UI_COLS:-0}" -gt 0 ] || UI_COLS=80
  UI_CLR=$(printf '\r\033[J')
fi
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  C_ACC=$(printf '\033[38;5;173m') C_DIM=$(printf '\033[90m') C_BOLD=$(printf '\033[1m') C_OFF=$(printf '\033[0m')
  C_OK=$(printf '\033[32m') C_WARN=$(printf '\033[33m') C_BAD=$(printf '\033[31m')
else
  C_ACC="" C_DIM="" C_BOLD="" C_OFF="" C_OK="" C_WARN="! " C_BAD="✗ "
fi

# wrap INDENT TEXT: later lines are indented so they line up with the first
wrap() {
  if [ -z "$UI_COLS" ]; then
    printf '%s' "$2"
  else
    printf '%s' "$2" | fold -s -w $((UI_COLS - $1)) | sed "2,\$s/^/$(printf '%*s' "$1" '')/"
  fi
}
# block TEXT [COLOUR]: a ● with a blank line above it; the lines after it hang under it
block() {
  printf '%s\n%s●%s %s%s%s\n' "$UI_CLR" "${2:-$C_ACC}" "$C_OFF" "$C_BOLD" "$(wrap 2 "$1")" "$C_OFF"
  corner=⎿
}
# line COLOUR NAME STATE [HINT]: "NAME — STATE"
line() {
  text=$(wrap 5 "$2 — $3")
  printf '%s  %s%s%s  %s%s—%s %s%s%s\n' "$UI_CLR" "$C_DIM" "$corner" "$C_OFF" \
    "${text%%— *}" "$C_DIM" "$C_OFF" "$1" "${text#*— }" "$C_OFF"
  corner=" "
  [ -z "${4:-}" ] || printf '       %s%s%s\n' "$C_DIM" "$(wrap 7 "$4")" "$C_OFF"
}
info() { line "" "$@"; }
ok() { line "$C_OK" "$@"; }
warn() { line "$C_WARN" "$@"; }
bad() { line "$C_BAD" "$@"; }
die() {
  {
    block "Failed" "$C_BAD"
    printf '  %s⎿%s  %s\n' "$C_DIM" "$C_OFF" "$(wrap 5 "$1")"
    [ -z "$ACTION" ] || failure "Nothing served, the error is above"
  } >&2
  exit 1
}

# set by commands that end with success or failure; empty for the scripts in Debian
ACTION=""
: "${began:=$(date +%s)}"
pick() { shift $(($$ % $#)) && printf '%s' "$1"; }
# every word has to work with -ed too, for success
VERB=${UI_VERB:-$(pick Baking Brewing Simmering Kneading Whisking Toasting Stirring Proofing Marinating Caramelizing \
  Cooking Percolating Pondering Musing Noodling Tinkering Puttering Conjuring Hatching Moseying \
  Booping Vibing Wandering Doodling Shuffling Untangling Crunching Combobulating Spelunking Sprouting)}
# waiting TEXT: shown with "✻ Baking…" two lines below, until the next line replaces both
waiting() {
  [ -n "$UI_COLS" ] || return 0
  trap 'printf "%s" "$UI_CLR"; exit 130' INT
  printf '%s\033[?7l\n\n%s✻ %s…%s\033[2A\r  %s%s  %s…%s\033[?7h' "$UI_CLR" "$C_ACC" "$VERB" "$C_OFF" \
    "$C_DIM" "$corner" "$*" "$C_OFF"
}
# closing COLOUR TEXT MESSAGE: the last lines of a command, "✻ TEXT 12s [Action - $ACTION]" and MESSAGE
closing() {
  secs=$(($(date +%s) - began))
  [ "$secs" -lt 60 ] || secs="$((secs / 60))m $((secs % 60))"
  printf '%s\n%s✻%s %s%s%s\n' "$UI_CLR" "$1" "$C_OFF" "$C_DIM" "$(wrap 2 "$2 ${secs}s [Action - $ACTION]")" "$C_OFF"
  printf '  %s⎿%s  %s%s%s\n' "$C_DIM" "$C_OFF" "$1" "$(wrap 5 "$3")" "$C_OFF"
}
success() { closing "$C_OK" "${VERB%ing}ed for" "$1"; }
failure() { closing "$C_BAD" "Burnt after" "$1"; }

spin() {
  start=$(date +%s) last="" tick=0
  while kill -0 $$ 2>/dev/null; do
    if [ $((tick % 5)) -eq 0 ]; then
      last=$(tail -c 400 "$2" | tr '\r' '\n' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' | grep '[^[:space:]]' | tail -n 1)
      secs=$(($(date +%s) - start))
    fi
    case $((tick % 8)) in
      0) f=· ;;
      1 | 7) f=✢ ;;
      2 | 6) f=✶ ;;
      3 | 5) f=✻ ;;
      4) f=✽ ;;
    esac
    printf '\r\033[?7l\033[K  %s%s%s  %s %s— %s…\n\033[K       %s%s\n\033[K\n\033[K%s%s %s… %s(%ss, ctrl+c to stop)%s\033[?7h\033[3A\r' \
      "$C_DIM" "$corner" "$C_OFF" "$1" "$C_DIM" "$3" "$last" "$C_OFF" \
      "$C_ACC" "$f" "$VERB" "$C_DIM" "$secs" "$C_OFF"
    tick=$((tick + 1))
    sleep 0.2
  done
}

# busy NAME DOING DONE COMMAND...: a line that says "NAME — DOING" with the command's latest output
# below it, then "NAME — DONE". If the command fails, the end of its log is shown.
# The command gets no stdin, so do not use this for anything that may ask a question.
busy() {
  name=$1 doing=$2 done_=$3
  shift 3
  if [ -z "$UI_COLS" ]; then
    info "$name" "$doing"
    "$@" </dev/null || return
    ok "$name" "$done_"
    return
  fi
  log=$(mktemp)
  spin "$name" "$log" "$doing" &
  spinner=$!
  trap 'kill "$spinner"; wait "$spinner" 2>/dev/null || :; rm -f "$log"; printf "%s" "$UI_CLR"; exit 130' INT
  rc=0
  # subshell: "$@" may be a function, and the trap must not print into the log
  ("$@") >"$log" 2>&1 </dev/null || rc=$?
  kill "$spinner"
  wait "$spinner" 2>/dev/null || :
  trap 'exit 130' INT
  if [ "$rc" -eq 0 ]; then
    ok "$name" "$done_"
  else
    bad "$name" "Failed, exit code $rc"
    tail -n 15 "$log" | tr -d '\r' | fold -s -w $((UI_COLS - 7)) | sed "s/^/       /"
  fi
  rm -f "$log"
  return "$rc"
}
