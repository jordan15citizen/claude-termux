"""Paths, settings, and running things in Termux and Debian."""

import json
import os
import re
import subprocess
from pathlib import Path

DISTRO = "debian"
REPO = "jordan15citizen/claude-termux"
MARKER = "claude-termux launcher"
VERSION_RE = r"\d+\.\d+\.\d+"

PREFIX = Path(os.environ.get("PREFIX", ""))
HOME = Path(os.environ.get("HOME", ""))
TMP = Path(os.environ.get("TMPDIR") or PREFIX / "tmp")
PD_BASE = Path(os.environ.get("PD_BASE") or PREFIX / "var/lib/proot-distro")
CONF = PREFIX / "etc/claude-termux.conf"
SHARE = PREFIX / "share/claude-termux"
COLORS = Path(os.environ.get("TERMUX_DIR") or HOME / ".termux") / "colors.properties"

PACKAGE = Path(__file__).resolve().parent
ROOT = PACKAGE.parent
FILES = PACKAGE / "files"
VERSION = (ROOT / "VERSION").read_text().strip()

CLAUDE = "/root/.local/bin/claude"


def in_termux():
    return "com.termux" in str(PREFIX)


def has(command):
    return any(os.access(f"{folder}/{command}", os.X_OK) for folder in os.get_exec_path())


def run(*cmd):
    return subprocess.run(cmd, stdin=subprocess.DEVNULL).returncode == 0


def output(*cmd):
    """What cmd prints, or None if it fails."""
    try:
        done = subprocess.run(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except FileNotFoundError:
        return None
    return done.stdout.decode(errors="replace").strip() if done.returncode == 0 else None


def login(*cmd, bind=None):
    """The command line that runs cmd in Debian, with the folder bind at /mnt."""
    return ["proot-distro", "login", DISTRO, *(["--bind", f"{bind}:/mnt"] if bind else []), "--", *cmd]


def rootfs():
    # proot-distro 5 and later, then older ones
    for path in PD_BASE / "containers" / DISTRO / "rootfs", PD_BASE / "installed-rootfs" / DISTRO:
        if (path / "etc/os-release").exists():
            return path
    return None


def debian_installed():
    # old proot-distro has no `list -q`
    names = output("proot-distro", "list", "-q") or ""
    return DISTRO in names.splitlines() or rootfs() is not None


def find_version(text):
    # proot-distro may print warnings before the version
    found = re.search(rf"^{VERSION_RE}", text or "", re.M)
    return found[0] if found else ""


def settings():
    try:
        lines = CONF.read_text().splitlines()
    except FileNotFoundError:
        return {}
    return dict(line.split("=", 1) for line in lines if "=" in line)


def is_ours(path):
    try:
        return MARKER in path.read_text(errors="replace")
    except OSError:
        return False


def npm_versions():
    """The npm tags of Claude Code, such as latest and stable. Empty if npm does not answer."""
    url = "https://registry.npmjs.org/-/package/@anthropic-ai/claude-code/dist-tags"
    try:
        return json.loads(output("curl", "-fsSL", "-m", "15", url) or "{}")
    except ValueError:
        return {}


def size_kb(path):
    return int((output("du", "-sk", str(path)) or "0").split()[0])
