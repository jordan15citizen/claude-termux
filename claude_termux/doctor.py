"""Checks the install and prints the fix for everything that is wrong."""

import os
import platform
import subprocess

from . import ui
from .system import CLAUDE, CONF, DISTRO, PD_BASE, PREFIX, debian_installed, find_version, has, in_termux, is_ours, login, run, settings


def check():
    """True if there is nothing to fix."""
    problems = 0

    def bad(name, state, fix):
        nonlocal problems
        problems += 1
        ui.bad(name, state, f"Fix: {fix}")

    ui.block("Setup")
    if not in_termux():
        bad("Termux", f"Not running in it ($PREFIX='{PREFIX}')", "run this inside the Termux app (F-Droid/GitHub build)")
        return False
    ui.ok("Termux", "Running")

    arch = platform.machine()
    if arch in ("aarch64", "arm64"):
        ui.ok("Architecture", arch)
    else:
        bad("Architecture", f"{arch} is not supported", "only aarch64 devices are supported")

    if has("proot-distro"):
        ui.ok("PRoot-Distro", "Installed")
    else:
        bad("PRoot-Distro", "Missing", "pkg install -y proot-distro   (or re-run ./install.sh)")

    ui.waiting("Looking for Debian")
    debian = has("proot-distro") and debian_installed()
    if debian:
        ui.ok("Debian", "Installed")
    else:
        bad(
            "Debian", f"Missing (not listed by proot-distro, no rootfs under {PD_BASE})",
            "proot-distro install debian   (or re-run ./install.sh). If it says the container exists "
            "but is broken: proot-distro remove debian, then re-run",
        )

    ui.block("Claude Code")
    ui.waiting("Looking inside Debian")
    installed = ""
    # Ask the container itself, so this works with any proot-distro storage layout.
    if debian and run(*login("test", "-x", CLAUDE)):
        ui.ok("Claude Code", "Installed")
        ui.waiting("Starting Claude Code")
        cmd = ["proot-distro", "login", DISTRO, "--shared-tmp", "--", "env", "DISABLE_AUTOUPDATER=1", CLAUDE, "--version"]
        done = subprocess.run(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        text = done.stdout.decode(errors="replace").strip()
        if done.returncode == 0:
            installed = find_version(text)
            # --version also works on builds that crash in a session (Bun 1.5.0 bug)
            ui.ok("Code Version", installed or text, "If claude still panics, see Troubleshooting in the README")
        else:
            first = text.partition("\n")[0]
            bad("Code Version", f"Did not start, exit code {done.returncode}: {first}", "re-run: CLAUDE_FORCE=1 ./install.sh")
    else:
        bad("Claude Code", "Missing in Debian", "re-run ./install.sh (add CLAUDE_FORCE=1 to force a reinstall)")

    pin = settings().get("CLAUDE_VERSION")
    if not pin:
        bad("Settings", f"Missing ({CONF})", "run ./install.sh")
    elif pin in ("latest", "stable"):
        ui.ok("Lock", f"Off, follows {pin}")
    elif not installed:
        ui.warn("Lock", f"{pin}, but the installed version is unknown")
    elif installed == pin:
        ui.ok("Lock", "On, version matches")
    else:
        bad(
            "Lock", f"{pin}, but {installed} is installed",
            f"CLAUDE_FORCE=1 ./install.sh   (or CLAUDE_VERSION={installed} ./install.sh to adopt it)",
        )

    launcher = PREFIX / "bin/claude"
    works = is_ours(launcher) and os.access(launcher, os.X_OK)
    if works and pin and pin not in ("latest", "stable"):
        if "DISABLE_AUTOUPDATER=1" in launcher.read_text():
            ui.ok("Updates", "Off")
        else:
            bad("Updates", "On, but the version is locked", "re-run ./install.sh")

    ui.block("Commands")
    if works:
        ui.ok("claude", "Installed")
    else:
        bad("claude", f"Missing or not ours ({launcher})", "re-run ./install.sh")
    # warn only: installs from before 0.2 do not have them
    for name in "claude-termux", "claude-here":
        if os.access(PREFIX / "bin" / name, os.X_OK):
            ui.ok(name, "Installed")
        else:
            ui.warn(name, "Missing", "Re-run the install one-liner to get it")

    if problems:
        ui.failure(f"Needs more time in the oven, problems found: {problems}, fixes above")
    else:
        ui.success("Cooked just right")
    return not problems
