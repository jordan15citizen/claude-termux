#!/bin/sh
# claude-termux device: summary of the phone plus a quick check that Claude Code should run smoothly.
# Read-only; changes nothing. Exit status: 0 unless the device cannot run it at all (not Termux, not aarch64).
# The thresholds below are rough rules of thumb, not measured limits.
set -u

PREFIX="${PREFIX:-}"
DISTRO="debian"
NET_TEST="${CLAUDE_TERMUX_NET_TEST:-1}" # 0 skips the two network timing requests

UI_COLS="" UI_CLR=""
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

WARNS=0
BADS=0
head_() { printf '\n  %s%s%s\n' "$C_ACC" "$*" "$C_OFF"; }
row() { printf '  %s%-9s%s %s\n' "$C_DIM" "$1" "$C_OFF" "$(wrap 12 "$2")"; }
ok() { printf '%s  %s✓%s %s\n' "$UI_CLR" "$C_OK" "$C_OFF" "$(wrap 4 "$*")"; }
fix_() { printf '    %s→%s %s\n' "$C_ACC" "$C_OFF" "$(wrap 6 "$*")"; }
warn() {
  printf '%s  %s!%s %s\n' "$UI_CLR" "$C_WARN" "$C_OFF" "$(wrap 4 "$1")"
  fix_ "$2"
  WARNS=$((WARNS + 1))
}
note() {
  printf '%s  %s•%s %s\n' "$UI_CLR" "$C_DIM" "$C_OFF" "$(wrap 4 "$1")"
  fix_ "$2"
}
bad() {
  printf '%s  %s✗%s %s\n' "$UI_CLR" "$C_BAD" "$C_OFF" "$(wrap 4 "$1")"
  fix_ "$2"
  BADS=$((BADS + 1))
}
waiting() { [ -z "$UI_COLS" ] || printf '\033[?7l  %s… %s%s\033[?7h' "$C_DIM" "$*" "$C_OFF"; }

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

title "Check my phone"

case "$PREFIX" in
  *com.termux*) ;;
  *)
    bad "not running in Termux (\$PREFIX='$PREFIX')" "run this inside the Termux app (F-Droid/GitHub build)"
    exit 1
    ;;
esac
arch=$(uname -m)
case "$arch" in
  aarch64 | arm64) ;;
  *)
    bad "unsupported architecture '$arch'" "only aarch64 devices are supported"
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

printf '%s' "$UI_CLR"
row Phone "${brand:-?} ${model:-?}"
row Android "${android:-?} (API ${sdk:-?}), ${rom:-ROM unknown}"
row Chip "${soc:-unknown}, $arch, ${cores:-?} cores"
row Memory "${ram_total:-?} MB RAM (${ram_avail:-?} MB available), swap ${swap_total:-0} MB"
row Storage "${free_mb:-?} MB free where Termux lives; proot-distro uses ${rootfs_mb:-0} MB now"
row Termux "${TERMUX_VERSION:-version unknown}, proot-distro ${pd_ver:-not installed}"

head_ "Will it run smoothly?"

if [ -n "${ram_total:-}" ]; then
  if [ "$ram_total" -lt 3000 ]; then
    warn "${ram_total} MB RAM is low" "Claude Code plus Android itself may get killed under memory pressure; close other apps, expect slowness."
  elif [ "$ram_total" -lt 5000 ]; then
    ok "${ram_total} MB RAM: fine for one session, close heavy apps first"
  else
    ok "${ram_total} MB RAM: plenty"
  fi
fi
if [ -n "${ram_avail:-}" ] && [ "$ram_avail" -lt 1200 ]; then
  warn "only ${ram_avail} MB RAM free right now" "Close background apps before starting a long session."
fi

if [ -n "${free_mb:-}" ]; then
  if [ "$free_mb" -lt 2000 ]; then
    warn "${free_mb} MB free storage" "A fresh install needs roughly 2 GB; free some space."
  else
    ok "${free_mb} MB free storage"
  fi
fi

if [ -n "${cores:-}" ] && [ "$cores" -lt 4 ]; then
  warn "${cores} CPU cores" "Startup and tool runs will feel slow under proot."
elif [ -n "${cores:-}" ]; then
  ok "${cores} CPU cores"
fi

if [ -n "${sdk:-}" ] && [ "$sdk" -ge 31 ] 2>/dev/null; then
  note "Android ${android:-12+} can kill Termux's background processes (phantom process killer)" "If sessions die while the screen is off, run termux-wake-lock before a long session."
fi
if [ -n "${brand:-}" ]; then
  case "$(printf '%s' "$brand" | tr 'A-Z' 'a-z')" in
    xiaomi | redmi | poco | oppo | realme | oneplus | vivo | huawei | honor)
      note "${brand} phones are aggressive about killing background apps" "Settings > Apps > Termux > Battery > No restrictions, and lock Termux in Recents."
      ;;
  esac
fi

if command -v proot-distro >/dev/null 2>&1 && [ -x "$PREFIX/bin/claude" ]; then
  waiting "Timing Claude Code"
  t0=$(now_ms)
  v=$(proot-distro login "$DISTRO" -- /root/.local/bin/claude --version </dev/null 2>/dev/null | head -n 1)
  t1=$(now_ms)
  ms=$((t1 - t0))
  if [ -z "$v" ]; then
    bad "claude did not answer inside Debian" "run: claude-termux doctor"
  elif [ "$ms" -gt 8000 ]; then
    warn "claude --version took ${ms} ms ($v)" "Slow start; the phone is busy or storage is slow."
  else
    ok "claude --version in ${ms} ms ($v)"
  fi
else
  warn "claude-termux is not installed yet" "Checks above still apply; install first to time the startup."
fi

if [ "$NET_TEST" != "0" ] && command -v curl >/dev/null 2>&1; then
  for host in claude.ai api.anthropic.com; do
    waiting "Timing $host"
    secs=$(curl -s -o /dev/null -m 8 -w '%{time_total}' "https://$host" 2>/dev/null)
    code=$?
    if [ "$code" -ne 0 ]; then
      warn "could not reach $host" "Check your connection; Claude Code needs it to log in and to answer."
    else
      ms=$(printf '%s' "$secs" | awk '{ printf "%d", $1 * 1000 }')
      if [ "$ms" -gt 2500 ]; then
        warn "$host answered in ${ms} ms" "Slow connection; replies will lag."
      else
        ok "$host answered in ${ms} ms"
      fi
    fi
  done
fi

printf '\n  '
if [ "$BADS" -gt 0 ]; then
  printf '%sSomething is broken%s, see the ✗ line above\n' "$C_BAD" "$C_OFF"
elif [ "$WARNS" -eq 0 ]; then
  printf '%sLooks good%s, Claude Code should run smoothly\n' "$C_OK" "$C_OFF"
elif [ "$WARNS" -le 2 ]; then
  printf '%sShould work%s, see the ! lines above\n' "$C_WARN" "$C_OFF"
else
  printf '%sExpect rough edges%s (%s ! lines above)\n' "$C_WARN" "$C_OFF" "$WARNS"
fi
printf '  %s%s%s\n' "$C_DIM" "$(wrap 2 "The limits used here are rough guesses.")" "$C_OFF"
exit 0
