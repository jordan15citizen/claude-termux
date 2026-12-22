"""Shows the phone and how well Claude Code should run on it. Read-only."""

import os
import platform
import shutil
import time

from . import ui
from .system import CLAUDE, PD_BASE, PREFIX, has, in_termux, login, output, size_kb


def prop(*names):
    for name in names:
        value = output("getprop", name)
        if value:
            return value.splitlines()[0]
    return None


def meminfo():
    """/proc/meminfo in MB."""
    with open("/proc/meminfo") as f:
        fields = (line.split() for line in f)
        return {name.rstrip(":"): int(value) // 1024 for name, value, *_ in fields}


def report():
    """True if nothing is broken."""
    ui.block("Phone")
    if not in_termux():
        ui.bad("Termux", f"Not running in it ($PREFIX='{PREFIX}')", "run this inside the Termux app (F-Droid/GitHub build)")
        return False
    arch = platform.machine()
    if arch not in ("aarch64", "arm64"):
        ui.bad("Architecture", f"{arch} is not supported", "only aarch64 devices are supported")
        return False

    ui.waiting("Reading phone details")
    brand = prop("ro.product.brand", "ro.product.manufacturer") or "?"
    model = prop("ro.product.model", "ro.product.device") or "?"
    android = prop("ro.build.version.release")
    sdk = prop("ro.build.version.sdk") or "?"
    rom = prop("ro.mi.os.version.name", "ro.miui.ui.version.name", "ro.build.version.oneui", "ro.build.display.id")
    chip = prop("ro.soc.model", "ro.board.platform", "ro.hardware.chipname")
    # not sched_getaffinity: Android lets background apps use only some of the cores
    cores = os.cpu_count()
    memory = meminfo()
    ram, ram_free = memory["MemTotal"], memory["MemAvailable"]
    storage = shutil.disk_usage(PREFIX).free // 1024**2
    debian = size_kb(PD_BASE) // 1024
    proot_distro = output("dpkg-query", "-W", "-f=${Version}", "proot-distro")
    if not proot_distro:
        proot_distro = "installed" if has("proot-distro") else "not installed"

    ui.info("Model", f"{brand} {model}")
    ui.info("Android", f"{android or '?'} (API {sdk})")
    ui.info("System", rom or "unknown")
    ui.info("Chip", f"{chip or 'unknown'} ({arch})")
    ui.info("Cores", str(cores))
    ui.info("RAM", f"{ram} MB ({ram_free} MB free)")
    ui.info("Swap", f"{memory['SwapTotal']} MB")
    ui.info("Storage", f"{storage} MB free")

    ui.block("Termux")
    ui.info("Version", os.environ.get("TERMUX_VERSION") or "unknown")
    ui.info("PRoot-Distro", proot_distro)
    ui.info("Debian", f"{debian} MB used")

    ui.block("Performance")
    if ram < 3000:
        ui.warn("RAM", "Low", "Claude Code plus Android itself may get killed under memory pressure; close other apps, expect slowness.")
    elif ram < 5000:
        ui.ok("RAM", "Fine for one session, close heavy apps first")
    else:
        ui.ok("RAM", "Plenty")
    if ram_free < 1200:
        ui.warn("Free RAM", f"Only {ram_free} MB right now", "Close background apps before starting a long session.")
    if storage < 2000:
        ui.warn("Storage", "Low", "A fresh install needs roughly 2 GB; free some space.")
    else:
        ui.ok("Storage", "Plenty")
    if cores < 4:
        ui.warn("CPU", f"Only {cores} cores", "Startup and tool runs will feel slow under proot.")
    else:
        ui.ok("CPU", "Good")

    works = time_claude()
    # 0 skips the two network timing requests
    if os.environ.get("CLAUDE_TERMUX_NET_TEST") != "0":
        time_network()

    ui.block("Tips")
    if sdk.isdigit() and int(sdk) >= 31:
        ui.info("Long Sessions", "Run termux-wake-lock first", f"Android {android or '12+'} can kill Termux in the background")
    if brand.lower() in "xiaomi redmi poco oppo realme oneplus vivo huawei honor".split():
        ui.info("Battery", "Settings > Apps > Termux > Battery > No restrictions", f"{brand} phones kill background apps quickly")
        ui.info("Recents", "Lock Termux there")
    ui.info("These Limits", "Rough guesses")

    if works:
        ui.success("Weighed and measured")
    else:
        ui.failure("Too raw to serve, see what is broken above")
    return works


def time_claude():
    if not has("proot-distro") or not (PREFIX / "bin/claude").exists():
        ui.warn("Claude Code", "Not installed yet")
        return True
    ui.waiting("Timing Claude Code")
    begin = time.monotonic()
    version = output(*login(CLAUDE, "--version"))
    ms = int((time.monotonic() - begin) * 1000)
    if not version:
        ui.bad("Claude Code", "Does not start", "run: claude-termux doctor")
        return False
    if ms > 8000:
        ui.warn("Claude Code", f"Starts in {ms} ms", "Slow start; the phone is busy or storage is slow.")
    else:
        ui.ok("Claude Code", f"Starts in {ms} ms")
    return True


def time_network():
    for host in "claude.ai", "api.anthropic.com":
        ui.waiting(f"Timing {host}")
        secs = output("curl", "-s", "-o", "/dev/null", "-m", "8", "-w", "%{time_total}", f"https://{host}")
        if secs is None:
            ui.warn(host, "Not reachable", "Check your connection; Claude Code needs it to log in and to answer.")
            continue
        ms = int(float(secs) * 1000)
        if ms > 2500:
            ui.warn(host, f"{ms} ms", "Slow connection; replies will lag.")
        else:
            ui.ok(host, f"{ms} ms")
