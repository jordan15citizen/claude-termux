"""Frees space by removing what can be downloaded again: package downloads, files left by
interrupted commands and, one by one after a "yes", older Claude Code versions."""

import re
import shutil

from . import ui
from .system import PREFIX, TMP, in_termux, login, output, run, size_kb

VERSIONS = "/root/.local/share/claude/versions"


def mb(kb):
    return f"{(kb + 512) // 1024} MB"


def clean():
    if not in_termux():
        ui.die("run this inside Termux.")
    ui.block("Free Up Space")
    freed = 0

    cache = PREFIX.parent.parent / "cache/apt/archives"
    ui.waiting("Clearing Termux package downloads")
    before = size_kb(cache)
    if output("pkg", "clean") is None:
        ui.warn("Termux Packages", "Not cleared", "Run: pkg clean")
    else:
        kb = before - size_kb(cache)
        freed += kb
        ui.ok("Termux Packages", f"{mb(kb)} cleared")

    ui.waiting("Clearing Debian package downloads")
    kb = output(*login("sh", "-c", "du -sk /var/cache/apt/archives | cut -f 1; apt-get clean >/dev/null"))
    if kb is None:
        ui.warn("Debian Packages", "Not cleared", "Run: claude-termux doctor")
    else:
        freed += int(kb)
        ui.ok("Debian Packages", f"{mb(int(kb))} cleared")

    for path in sorted(TMP.glob("claude-termux*")):
        # what mktemp and tempfile make: a dot and 6 or 8 random characters
        if not re.fullmatch(r"claude-termux(-update|-style|-rc)?\.\w{6,8}", path.name):
            continue
        kb = size_kb(path)
        if path.is_dir():
            shutil.rmtree(path)
        else:
            path.unlink()
        freed += kb
        ui.ok(path.name, f"{mb(kb)} cleared")

    ui.waiting("Looking for older Claude Code versions")
    # prints "KB VERSION" for every version the claude link does not point to
    old = output(*login("sh", "-c", (
        f"cd {VERSIONS} || exit; "
        'keep=$(readlink /root/.local/bin/claude) && keep=${keep##*/} && [ -f "$keep" ] || exit; '
        'for v in [0-9]*; do [ "$v" = "$keep" ] || du -sk "$v"; done'
    )))
    if not old:
        ui.ok("Older Claude Code", "None")
    for entry in (old or "").splitlines():
        kb, version = entry.split()
        ui.block(f"Remove Claude Code {version}?", ui.YELLOW)
        ui.info("Size", mb(int(kb)))
        ui.info("In Use", "No")
        ui.info("Keep It", "If you may need to go back to it")
        if not ui.ask():
            ui.ok(f"Claude Code {version}", "Kept")
        elif run(*login("rm", "-f", f"{VERSIONS}/{version}")):
            freed += int(kb)
            ui.ok(f"Claude Code {version}", "Removed")
        else:
            ui.warn(f"Claude Code {version}", "Could not remove it")

    ui.success(f"The kitchen is clean, {mb(freed)} freed")
