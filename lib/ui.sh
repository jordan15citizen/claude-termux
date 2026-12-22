# Output helpers, sourced by install.sh, style.sh, the launcher and the scripts that run in Debian.
UI_COLS="" UI_CLR=""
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
  C_ACC="" C_DIM="" C_BOLD="" C_OFF="" C_OK="" C_WARN="" C_BAD=""
fi

# wrap INDENT TEXT: later lines are indented so they line up with the first
wrap() {
  if [ -z "$UI_COLS" ]; then
    printf '%s' "$2"
  else
    printf '%s' "$2" | fold -s -w $((UI_COLS - $1)) | sed "2,\$s/^/$(printf '%*s' "$1" '')/"
  fi
}
title() { printf '\n%s✻%s %s%s%s\n\n' "$C_ACC" "$C_OFF" "$C_BOLD" "$*" "$C_OFF"; }
head_() { printf '\n  %s%s%s\n' "$C_ACC" "$*" "$C_OFF"; }
row() { printf '  %s%-9s%s %s\n' "$C_DIM" "$1" "$C_OFF" "$(wrap 12 "$2")"; }
step() { printf '%s  %s›%s %s\n' "$UI_CLR" "$C_ACC" "$C_OFF" "$(wrap 4 "$*")"; }
ok() { printf '%s  %s✓%s %s\n' "$UI_CLR" "$C_OK" "$C_OFF" "$(wrap 4 "$*")"; }
warn() { printf '%s  %s!%s %s\n' "$UI_CLR" "$C_WARN" "$C_OFF" "$(wrap 4 "$*")"; }
bad() { printf '%s  %s✗%s %s\n' "$UI_CLR" "$C_BAD" "$C_OFF" "$(wrap 4 "$*")" >&2; }
die() {
  bad "$*"
  exit 1
}

# waiting TEXT: shown until the next line replaces it
waiting() { [ -z "$UI_COLS" ] || printf '\033[?7l  %s… %s%s\033[?7h' "$C_DIM" "$*" "$C_OFF"; }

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
    printf '\r\033[?7l\033[K  %s%s%s %s %s%ss\n\033[K    %s%s\033[?7h\033[A\r' \
      "$C_ACC" "$f" "$C_OFF" "$1" "$C_DIM" "$secs" "$last" "$C_OFF"
    tick=$((tick + 1))
    sleep 0.2
  done
}

# busy LABEL COMMAND...: spinner with the command's latest output line; its log is shown if it fails.
# The command gets no stdin, so do not use this for anything that may ask a question.
busy() {
  label=$1
  shift
  if [ -z "$UI_COLS" ]; then
    step "$label"
    "$@" </dev/null || return
    ok "$label"
    return
  fi
  log=$(mktemp)
  spin "$label" "$log" &
  spinner=$!
  trap 'kill "$spinner"; rm -f "$log"; printf "%s" "$UI_CLR"; exit 130' INT
  rc=0
  "$@" >"$log" 2>&1 </dev/null || rc=$?
  kill "$spinner"
  wait "$spinner" 2>/dev/null || :
  trap 'exit 130' INT
  if [ "$rc" -eq 0 ]; then
    ok "$label"
  else
    bad "$label (exit $rc)"
    tail -n 15 "$log" | tr -d '\r' | fold -s -w $((UI_COLS - 4)) | sed "s/^/    /" >&2
  fi
  rm -f "$log"
  return "$rc"
}
