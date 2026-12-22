#!/bin/sh
# claude-termux device: summary of the phone plus a quick check that Claude Code should run smoothly.
# Read-only; changes nothing. Exit status: 0 unless the device cannot run it at all (not Termux, not aarch64).
# The thresholds below are rough rules of thumb, not measured limits.
set -u

PREFIX="${PREFIX:-}"
DISTRO="debian"
NET_TEST="${CLAUDE_TERMUX_NET_TEST:-1}" # 0 skips the two network timing requests

UI_COLS="" UI_CLR="" corner=" "
if [ -t 1 ]; then
  { UI_COLS=$(stty size <&3 2>/dev/null); } 3>&1
  UI_COLS=${UI_COLS#* }
  [ "${UI_COLS:-0}" -gt 0 ] || UI_COLS=80
  UI_CLR=$(printf '\r\033[J')
fi
# Colour only on a terminal, and never when NO_COLOR is set (https://no-color.org).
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
BADS=0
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
bad() {
  line "$C_BAD" "$@"
  BADS=$((BADS + 1))
}
ACTION=Device began=$(date +%s)
pick() { shift $(($$ % $#)) && printf '%s' "$1"; }
VERB=$(pick Baking Brewing Simmering Kneading Whisking Toasting Stirring Proofing Marinating Caramelizing \
  Cooking Percolating Pondering Musing Noodling Tinkering Puttering Conjuring Hatching Moseying \
  Booping Vibing Wandering Doodling Shuffling Untangling Crunching Combobulating Spelunking Sprouting)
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

prop() { getprop "$1" 2>/dev/null | head -n 1; }
firstprop() {
  for p in "$@"; do
    v=$(prop "$p")
    if [ -n "$v" ]; then
      printf '%s' "$v"
      return 0
    fi
  done
  return 1
}
meminfo_mb() { awk -v k="$1" '$1 == k":" { printf "%d", $2 / 1024 }' /proc/meminfo 2>/dev/null; }
now_ms() {
  t=$(date +%s%N 2>/dev/null)
  case "$t" in
    *[!0-9]* | "") date +%s | awk '{ print $1 * 1000 }' ;;
    *) printf '%s' "$((t / 1000000))" ;;
  esac
}

block "Phone"

case "$PREFIX" in
  *com.termux*) ;;
  *)
    bad "Termux" "Not running in it (\$PREFIX='$PREFIX')" "run this inside the Termux app (F-Droid/GitHub build)"
    exit 1
    ;;
esac
arch=$(uname -m)
case "$arch" in
  aarch64 | arm64) ;;
  *)
    bad "Architecture" "$arch is not supported" "only aarch64 devices are supported"
    exit 1
    ;;
esac

waiting "Reading phone details"
brand=$(firstprop ro.product.brand ro.product.manufacturer)
model=$(firstprop ro.product.model ro.product.device)
android=$(prop ro.build.version.release)
sdk=$(prop ro.build.version.sdk)
rom=$(firstprop ro.mi.os.version.name ro.miui.ui.version.name ro.build.version.oneui ro.build.display.id)
soc=$(firstprop ro.soc.model ro.board.platform ro.hardware.chipname)
cores=$(nproc 2>/dev/null || grep -c '^processor' /proc/cpuinfo 2>/dev/null)
ram_total=$(meminfo_mb MemTotal)
ram_avail=$(meminfo_mb MemAvailable)
swap_total=$(meminfo_mb SwapTotal)
free_mb=$(df -Pk "$PREFIX" 2>/dev/null | awk 'NR == 2 { printf "%d", $4 / 1024 }')
rootfs_mb=$(du -sm "${PD_BASE:-$PREFIX/var/lib/proot-distro}" 2>/dev/null | awk '{ print $1 }')
pd_ver=$(dpkg-query -W -f='${Version}' proot-distro 2>/dev/null)
[ -z "$pd_ver" ] && command -v proot-distro >/dev/null 2>&1 && pd_ver=installed

info "Model" "${brand:-?} ${model:-?}"
info "Android" "${android:-?} (API ${sdk:-?})"
info "System" "${rom:-unknown}"
info "Chip" "${soc:-unknown} ($arch)"
info "Cores" "${cores:-?}"
info "RAM" "${ram_total:-?} MB (${ram_avail:-?} MB free)"
info "Swap" "${swap_total:-0} MB"
info "Storage" "${free_mb:-?} MB free"

block "Termux"
info "Version" "${TERMUX_VERSION:-unknown}"
info "PRoot-Distro" "${pd_ver:-not installed}"
info "Debian" "${rootfs_mb:-0} MB used"

block "Performance"

if [ -n "${ram_total:-}" ]; then
  if [ "$ram_total" -lt 3000 ]; then
    warn "RAM" "Low" "Claude Code plus Android itself may get killed under memory pressure; close other apps, expect slowness."
  elif [ "$ram_total" -lt 5000 ]; then
    ok "RAM" "Fine for one session, close heavy apps first"
  else
    ok "RAM" "Plenty"
  fi
fi
if [ -n "${ram_avail:-}" ] && [ "$ram_avail" -lt 1200 ]; then
  warn "Free RAM" "Only ${ram_avail} MB right now" "Close background apps before starting a long session."
fi

if [ -n "${free_mb:-}" ]; then
  if [ "$free_mb" -lt 2000 ]; then
    warn "Storage" "Low" "A fresh install needs roughly 2 GB; free some space."
  else
    ok "Storage" "Plenty"
  fi
fi

if [ -n "${cores:-}" ] && [ "$cores" -lt 4 ]; then
  warn "CPU" "Only ${cores} cores" "Startup and tool runs will feel slow under proot."
elif [ -n "${cores:-}" ]; then
  ok "CPU" "Good"
fi

if command -v proot-distro >/dev/null 2>&1 && [ -x "$PREFIX/bin/claude" ]; then
  waiting "Timing Claude Code"
  t0=$(now_ms)
  v=$(proot-distro login "$DISTRO" -- /root/.local/bin/claude --version </dev/null 2>/dev/null | head -n 1)
  t1=$(now_ms)
  ms=$((t1 - t0))
  if [ -z "$v" ]; then
    bad "Claude Code" "Does not start" "run: claude-termux doctor"
  elif [ "$ms" -gt 8000 ]; then
    warn "Claude Code" "Starts in ${ms} ms" "Slow start; the phone is busy or storage is slow."
  else
    ok "Claude Code" "Starts in ${ms} ms"
  fi
else
  warn "Claude Code" "Not installed yet"
fi

if [ "$NET_TEST" != "0" ] && command -v curl >/dev/null 2>&1; then
  for host in claude.ai api.anthropic.com; do
    waiting "Timing $host"
    secs=$(curl -s -o /dev/null -m 8 -w '%{time_total}' "https://$host" 2>/dev/null)
    code=$?
    if [ "$code" -ne 0 ]; then
      warn "$host" "Not reachable" "Check your connection; Claude Code needs it to log in and to answer."
    else
      ms=$(printf '%s' "$secs" | awk '{ printf "%d", $1 * 1000 }')
      if [ "$ms" -gt 2500 ]; then
        warn "$host" "${ms} ms" "Slow connection; replies will lag."
      else
        ok "$host" "${ms} ms"
      fi
    fi
  done
fi

block "Tips"
if [ -n "${sdk:-}" ] && [ "$sdk" -ge 31 ] 2>/dev/null; then
  info "Long Sessions" "Run termux-wake-lock first" "Android ${android:-12+} can kill Termux in the background"
fi
case "$(printf '%s' "$brand" | tr 'A-Z' 'a-z')" in
  xiaomi | redmi | poco | oppo | realme | oneplus | vivo | huawei | honor)
    info "Battery" "Settings > Apps > Termux > Battery > No restrictions" "${brand} phones kill background apps quickly"
    info "Recents" "Lock Termux there"
    ;;
esac
info "These Limits" "Rough guesses"

if [ "$BADS" -gt 0 ]; then
  failure "Too raw to serve, see what is broken above"
else
  success "Weighed and measured"
fi
exit 0
