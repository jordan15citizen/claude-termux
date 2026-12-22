"""Removes what install wrote. Debian and proot-distro go only after a "yes" each."""

import os
import shutil
import subprocess

from . import ui
from .style import our_theme, restore_colors
from .system import CONF, DISTRO, PREFIX, SHARE, debian_installed, has, in_termux, is_ours


def uninstall():
    if not in_termux():
        ui.die("run this inside Termux.")
    ui.block("Uninstall")
    claude = PREFIX / "bin/claude"
    backup = claude.with_name("claude.bak")
    if not claude.exists():
        ui.info("claude", "Not there")
    elif not is_ours(claude):
        ui.info("claude", "Left alone, not ours")
    else:
        claude.unlink()
        ui.ok("claude", "Removed")
        if backup.exists():
            backup.rename(claude)
            ui.ok("Old claude Command", "Restored")

    for name in "claude-here", "claude-termux":
        path = PREFIX / "bin" / name
        if is_ours(path):
            path.unlink()
            ui.ok(name, "Removed")
    claux = PREFIX / "bin/claux"
    if claux.is_symlink() and os.readlink(claux) == "claude-termux":
        claux.unlink()
        ui.ok("claux", "Removed")
    if our_theme():
        restore_colors()
    shutil.rmtree(SHARE, ignore_errors=True)
    if CONF.exists():
        CONF.unlink()
        ui.ok("Settings", "Removed")

    debian = has("proot-distro") and debian_installed()
    if debian:
        ui.block("Remove Debian Too?", ui.YELLOW)
        ui.bad("Claude Code", "Will be deleted")
        ui.bad("Its Login", "Will be deleted")
        ui.bad("Your Files in Debian", "Will be deleted")
        if not ui.ask():
            ui.ok("Debian", "Kept")
            ui.info("Remove Later", f"proot-distro remove {DISTRO}")
        elif subprocess.run(["proot-distro", "remove", DISTRO]).returncode:
            ui.warn("Debian", "Could not remove it", f"Run: proot-distro remove {DISTRO}")
        else:
            ui.ok("Debian", "Removed")
            debian = False
    else:
        ui.info("Debian", "Not installed")

    if not debian and has("proot-distro"):
        ui.block("Remove PRoot-Distro Too?", ui.YELLOW)
        ui.info("Claude-Termux", "No longer needs it")
        ui.info("Other Distros", "Need it, if you have any")
        if ui.ask():
            remove_package("proot-distro")
        else:
            ui.ok("PRoot-Distro", "Kept")
            ui.info("Remove Later", "pkg uninstall proot-distro")

    # used by the menu of older versions
    for name in "gum", "dialog":
        if has(name):
            remove_package(name)
    ui.block("Uninstalled", ui.GREEN)


def remove_package(name):
    if subprocess.run(["pkg", "uninstall", "-y", name]).returncode:
        ui.warn(name, "Could not remove it", f"Run: pkg uninstall {name}")
