"""The claude-termux command.

The other modules are imported by the command that needs them, so that --help and
the menu start fast.
"""

import os
import re
import signal
import subprocess
import sys
import time

from . import ui
from .system import CLAUDE, CONF, PREFIX, REPO, TMP, VERSION, VERSION_RE, find_version, login, npm_versions, output, settings
from .ui import ACCENT, BOLD, BRIM, DIM, FUR, GREEN, HAT, OFF, YELLOW

# command, short form, help text
HELP = {
    "Claude Code": [
        ("here", "he", "start Claude in this folder"),
        ("new-version", "nv", "look for a newer version"),
        ("lock-pin", "lp", "stay on this version, or for another: lock-pin 2.1.346"),
        ("unlock-pin", "ulp", "get the newest, updates itself"),
    ],
    "Health": [
        ("doctor", "d", "check the install"),
        ("device", "dv", "check the phone"),
        ("fix", "f", "check, reinstall if broken"),
        ("clean", "c", "free up space"),
    ],
    "Look": [
        ("style", "st", "all, prompt, tools, termux, theme [amoled] or undo"),
    ],
    "claude-termux": [
        ("menu", "m", "open the menu"),
        ("update", "up", "get the newest release"),
        ("install", "i", "run the installer again"),
        ("uninstall", "un", "remove it, asks about Debian"),
    ],
    "Flags": [
        ("--help", "-h", "this help"),
        ("--version", "-v", "installed versions"),
        ("--changelog", "", "what changed in each release"),
    ],
}
SHORT = {short: name for group in HELP.values() for name, short, _ in group if short}


def usage():
    if ui.CHRISTMAS:
        ui.put(f"\n   {HAT}▟█▙{FUR}●{OFF}  {HAT}Merry{OFF} {GREEN}Christmas!{OFF}\n  {BRIM}▄▄▄▄▄{OFF}\n")
        eyes = "^ ^"
    else:
        ui.put(f"\n  {ACCENT}╭───╮{OFF}\n")
        eyes = "• •"
    side = f"{ACCENT}│{OFF}"
    ui.put(f"  {side}{eyes}{side}  {ACCENT}✻{OFF} {BOLD}claude-termux {VERSION}{OFF}\n")
    ui.put(f"  {side} ᴗ {side}  claux [command]\n")
    ui.put(f"  {ACCENT}╰┬─┬╯{OFF}  {DIM}or claude-termux [command]{OFF}\n")
    for group, commands in HELP.items():
        ui.put(f"\n  {ACCENT}{group}{OFF}\n")
        for name, short, text in commands:
            ui.put(f"  {BOLD}{name:<11}{OFF} {DIM}{short:<3}{OFF}  {ui.wrap(19, text)}\n")
    more = ui.wrap(2, "For Claude Code's own help: claude --help")
    ui.put(f"\n  {DIM}{more}{OFF}\n")


def version():
    print(f"claude-termux {VERSION}")
    print(f"Claude Code setting: {settings().get('CLAUDE_VERSION', 'unknown')} (from {CONF})")


def new_version():
    ui.block("Claude Code Version")
    pin = settings().get("CLAUDE_VERSION", "unknown")
    ui.waiting("Asking npm")
    tags = npm_versions()
    if not tags:
        ui.die("could not reach the npm registry")
    latest = tags["latest"]
    ui.info("Yours", pin)
    ui.info("Latest", latest)
    ui.info("Stable", tags.get("stable", "?"))
    if pin in (latest, "latest"):
        ui.block("You Have the Newest", GREEN)
        return
    ui.block("Newer Version Available", YELLOW)
    ui.info("Yours Is Locked", "Some builds crash on phones (anthropics/claude-code#117449)")
    ui.info("Try It", f"claude-termux lock-pin {latest}")
    ui.info("Go Back", f"claude-termux lock-pin {pin}")


def lock_pin(wanted=""):
    from .install import install

    ui.start("Lock")
    ui.block("Lock Version")
    if not wanted:
        ui.waiting("Checking which version you have")
        wanted = find_version(output(*login(CLAUDE, "--version")))
        if not wanted:
            ui.die("could not tell which version is installed. Run: claude-termux doctor")
    if not re.fullmatch(VERSION_RE, wanted):
        ui.die("lock-pin takes a version number, for example: claude-termux lock-pin 2.1.355")
    ui.ok("Code Version", wanted)
    install(wanted, keep=True)


def unlock_pin():
    from .install import install

    ui.start("Unlock")
    ui.block("Unlock Version")
    ui.ok("Code Version", "Newest")
    pin = settings().get("CLAUDE_VERSION", "")
    install("latest", keep=True)
    ui.block("If Claude Code Crashes", YELLOW)
    ui.info("Go Back", f"claude-termux lock-pin {pin if re.fullmatch(VERSION_RE, pin) else 'X.Y.Z'}")


def fix():
    from . import doctor
    from .install import install

    ui.start("Doctor")
    if doctor.check():
        return 0
    ui.start("Fix")
    ui.block("Found a Problem, Installing Again", YELLOW)
    install(settings().get("CLAUDE_VERSION"))
    ui.start("Doctor")
    return not doctor.check()


def update(*args):
    import tempfile

    began = time.time()
    ui.start("Update")
    ui.block("Update")
    repo = os.environ.get("CLAUDE_TERMUX_REPO") or settings().get("REPO") or REPO
    ref = os.environ.get("CLAUDE_TERMUX_REF") or "main"
    with tempfile.NamedTemporaryFile("r", prefix="claude-termux-update.", dir=TMP) as tmp:
        ui.waiting(f"Fetching the installer from github.com/{repo} ({ref})")
        if output("curl", "-fsSL", "-o", tmp.name, f"https://raw.githubusercontent.com/{repo}/{ref}/install.sh") is None:
            ui.die("download failed")
        found = re.search(r'^CLAUDE_TERMUX_VERSION="(.*)"$', tmp.read(), re.M)
        newest = found[1] if found else "unknown"
        chosen = any(os.environ.get(name) for name in ("CLAUDE_VERSION", "CLAUDE_FORCE", "CLAUDE_TERMUX_REF"))
        if newest == VERSION and not chosen:
            ui.ok("Claude-Termux", f"Newest already ({VERSION})")
            return 0
        ui.info("Yours", VERSION)
        ui.ok("Newest", newest)
        env = {
            "CLAUDE_TERMUX_REPO": repo, "CLAUDE_TERMUX_REF": ref,
            "CLAUDE_TERMUX_BEGAN": str(int(began)), "UI_ACTION": "Update",
        }
        return subprocess.run(["sh", tmp.name, *args], env=os.environ | env).returncode


def run_install():
    from .install import install

    ui.start(os.environ.get("UI_ACTION") or "Install")
    install()


def run_doctor():
    from . import doctor

    ui.start("Doctor")
    return not doctor.check()


def run_device():
    from . import device

    ui.start("Device")
    return not device.report()


def run_clean():
    from . import clean

    ui.start("Clean")
    clean.clean()


def run_style(*args):
    from . import style

    ui.start("Style")
    style.style(*args)


def run_uninstall():
    from .uninstall import uninstall

    uninstall()


def show_menu():
    from . import menu

    return menu.show()


def show_changelog():
    from . import changelog

    changelog.show()


def here(*args):
    os.execv(PREFIX / "bin/claude-here", ["claude-here", *args])


COMMANDS = {
    "here": here,
    "new-version": new_version,
    "lock-pin": lock_pin,
    "unlock-pin": unlock_pin,
    "doctor": run_doctor,
    "device": run_device,
    "fix": fix,
    "clean": run_clean,
    "style": run_style,
    "menu": show_menu,
    "update": update,
    "install": run_install,
    "uninstall": run_uninstall,
    "--help": usage,
    "--version": version,
    "--changelog": show_changelog,
}


def main():
    signal.signal(signal.SIGPIPE, signal.SIG_DFL)
    # so that finally and with blocks clean up
    for sig in signal.SIGTERM, signal.SIGHUP:
        signal.signal(sig, lambda *_: sys.exit(1))
    name, *args = sys.argv[1:] or ["menu" if sys.stdin.isatty() and sys.stdout.isatty() else "--help"]
    name = SHORT.get(name, name)
    name = {"help": "--help", "version": "--version"}.get(name, name)
    if name not in COMMANDS:
        print(f'claude-termux: unknown command "{name}". See: claude-termux --help', file=sys.stderr)
        return 2
    try:
        return COMMANDS[name](*args) or 0
    except KeyboardInterrupt:
        ui.put(ui.CLR)
        return 130
