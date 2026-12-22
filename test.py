#!/usr/bin/env python3
"""Tests claude-termux and writes logs/:
  test.log    every check with its full output
  error.log   only the checks that failed (empty when all passed)
  device.log  your real install and phone (read-only; only inside Termux)

The commands run in a temporary folder with fake pkg, apt-get, curl and proot-distro,
so your install, Debian and settings are not touched. Exit status: 1 if a check failed.
"""

import io
import os
import pty
import re
import select
import shutil
import subprocess
import sys
import tempfile
import time
import traceback
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

sys.dont_write_bytecode = True
CHECKOUT = Path(__file__).resolve().parent
sys.path.insert(0, str(CHECKOUT))

from claude_termux import ui
from claude_termux.changelog import render
from claude_termux.install import DEFAULT_VERSION as PIN
from claude_termux.system import FILES, MARKER, VERSION, has

OLD, NEWEST = "2.1.340", "9.9.9"
LOGS = CHECKOUT / "logs"

STUBS = {
    "uname": "echo aarch64",
    "dpkg": "",
    "apt-get": "",
    "termux-reload-settings": "",
    "pkg": '[ "$1" != clean ] || rm -f "$PREFIX/../../cache/apt/archives/"*',
    "curl": """
        out=""
        for a in "$@"; do
          [ "$out" != next ] || out=$a
          [ "$a" != -o ] || out=next
        done
        case "$*" in
          *dist-tags*) echo "{\\"stable\\":\\"$OLD\\",\\"latest\\":\\"$NEWEST\\"}" ;;
          *claude.ai/install.sh*) cp "$BOX/claude-installer" "$out" ;;
          *raw.githubusercontent.com*) printf 'CLAUDE_TERMUX_VERSION="%s"\\nexec sh "%s/install.sh"\\n' "$REMOTE" "$CHECKOUT" >"$out" ;;
          *archive*) tar -czf "$out" -C "$CHECKOUT/.." --exclude=.git "${CHECKOUT##*/}" ;;
          *) exit 22 ;;
        esac""",
    # runs the command here, with /mnt and /root pointing into the box
    "proot-distro": """
        root="$PREFIX/var/lib/proot-distro/containers/debian/rootfs"
        case "$1" in
          list) [ ! -e "$root/etc/os-release" ] || echo debian; exit ;;
          install) mkdir -p "$root/etc" "$root/root" "$root/cache"; touch "$root/etc/os-release"; exit ;;
          remove) rm -r "$root"; exit ;;
        esac
        mnt=""
        while [ "$1" != -- ]; do
          [ "$1" != --bind ] || mnt=${2%:*}
          shift
        done
        shift
        n=$#
        while [ "$n" -gt 0 ]; do
          a=$(printf '%s' "$1" | sed -e "s#/root/#$root/root/#g" -e "s#/var/cache/apt/archives#$root/cache#g" -e "s#/mnt/#$mnt/#g")
          shift
          set -- "$@" "$a"
          n=$((n - 1))
        done
        HOME="$root/root" exec "$@\"""",
}
INSTALLER = """
v=${1:-$NEWEST}
[ "$v" != stable ] || v=$OLD
mkdir -p "$HOME/.local/bin" "$HOME/.local/share/claude/versions"
printf '#!/bin/sh\\necho "%s (Claude Code)"\\n' "$v" >"$HOME/.local/share/claude/versions/$v"
chmod +x "$HOME/.local/share/claude/versions/$v"
ln -sf "$HOME/.local/share/claude/versions/$v" "$HOME/.local/bin/claude"
"""


class Box:
    """A fake Termux in a temporary folder. out collects what its commands print."""

    def __init__(self, folder):
        self.out = io.StringIO()
        self.path = folder
        self.prefix = folder / "com.termux/files/usr"
        self.home = folder / "com.termux/files/home"
        self.cache = folder / "com.termux/cache/apt/archives"
        self.tmp = self.prefix / "tmp"
        self.share = self.prefix / "share/claude-termux"
        self.debian = self.prefix / "var/lib/proot-distro/containers/debian/rootfs"
        self.versions = self.debian / "root/.local/share/claude/versions"
        self.calls_file = folder / "calls"
        for path in self.prefix / "bin", self.prefix / "etc", self.tmp, self.home, self.cache, folder / "stub":
            path.mkdir(parents=True)
        (self.prefix / "bin/sh").symlink_to(shutil.which("sh"))
        (self.prefix / "bin/python3").symlink_to(sys.executable)
        for name, script in STUBS.items():
            path = folder / "stub" / name
            path.write_text(f'#!/bin/sh\nprintf "%s\\n" "{name} $*" >>"$BOX/calls"\n{script}\n')
            path.chmod(0o755)
        (folder / "claude-installer").write_text(INSTALLER)

    def env(self, **extra):
        keep = {name: os.environ[name] for name in ("LANG", "LD_PRELOAD", "TERM") if name in os.environ}
        return keep | {
            "PREFIX": str(self.prefix), "HOME": str(self.home), "TMPDIR": str(self.tmp),
            "PATH": f"{self.path}/stub:{self.prefix}/bin:{os.environ['PATH']}",
            "BOX": str(self.path), "CHECKOUT": str(CHECKOUT), "OLD": OLD, "NEWEST": NEWEST, "REMOTE": VERSION,
        } | extra

    def run(self, *cmd, code=0, answers="", **env):
        """Runs cmd in the box and returns what it printed."""
        self.calls_file.write_text("")
        # a new session: without a terminal, questions are read from stdin
        done = subprocess.run(
            cmd, env=self.env(**env), cwd=self.home, input=answers, text=True,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True,
        )
        self.out.write(f"$ {' '.join(map(str, cmd))}\n{done.stdout}\n")
        assert done.returncode == code, f"exit code {done.returncode}, expected {code}"
        return done.stdout

    def ct(self, *args, **kwargs):
        return self.run(self.prefix / "bin/claude-termux", *args, **kwargs)

    def calls(self):
        return self.calls_file.read_text()

    def conf(self):
        return (self.prefix / "etc/claude-termux.conf").read_text().splitlines()

    def launcher(self):
        return (self.prefix / "bin/claude").read_text()


def syntax(box):
    for path in [*CHECKOUT.glob("*.sh"), *CHECKOUT.glob("patches/*.sh"), *CHECKOUT.glob("claude_termux/files/*.sh")]:
        box.run("sh", "-n", path)
    for path in CHECKOUT.glob("claude_termux/*.py"):
        compile(path.read_text(), path, "exec")


def shellcheck(box):
    box.run("shellcheck", "-s", "sh", *CHECKOUT.glob("*.sh"), *CHECKOUT.glob("patches/*.sh"))
    launchers = [box.prefix / "bin" / name for name in ("claude", "claude-here", "claude-termux")]
    box.run("shellcheck", "-s", "sh", *launchers)
    box.run("shellcheck", "-s", "bash", FILES / "style-shell.sh")


def versions_match(box):
    assert f'\nCLAUDE_TERMUX_VERSION="{VERSION}"\n' in (CHECKOUT / "install.sh").read_text()
    assert f"\n## [{VERSION}]" in (CHECKOUT / "CHANGELOG.md").read_text()


def install(box):
    box.run("sh", CHECKOUT / "install.sh")


def fresh_install(box):
    out = box.run("sh", "-s", answers=(CHECKOUT / "install.sh").read_text())
    assert re.search(r"✻ \w+ed for \d+s \[Action - Install\]", out)
    assert f"CLAUDE_VERSION={PIN}" in box.conf()
    assert "DISABLE_AUTOUPDATER=1" in box.launcher()
    assert os.readlink(box.prefix / "bin/claux") == "claude-termux"
    assert box.run(box.prefix / "bin/claude", "--version") == f"{PIN} (Claude Code)\n"
    assert not list(box.tmp.iterdir())


def install_again(box):
    # the layout of 0.10 and older
    (box.share / "lib").mkdir()
    (box.share / "lib/menu.sh").touch()
    (box.share / "clean.sh").touch()
    box.run("sh", CHECKOUT / "install.sh")
    assert "claude.ai/install.sh" not in box.calls()
    assert not (box.share / "clean.sh").exists()
    assert "menu needs a terminal" in box.run("sh", box.share / "lib/menu.sh", box.prefix / "bin/claude-termux", code=1)


def no_network(box):
    curl = box.path / "stub/curl"
    works = curl.read_text()
    curl.write_text("#!/bin/sh\nexit 6\n")
    assert "could not download" in box.run("sh", CHECKOUT / "install.sh", code=1)
    assert "could not download" in box.run("sh", "-s", answers=(CHECKOUT / "install.sh").read_text(), code=1)
    assert not (box.prefix / "etc/claude-termux.conf").exists()
    assert not list(box.tmp.iterdir())
    curl.write_text(works)


def not_ours(box):
    commands = [box.prefix / "bin" / name for name in ("claude", "claude-here", "claux")]
    for path in commands:
        path.write_text("mine")
    install(box)
    assert MARKER in box.launcher()
    box.ct("uninstall", answers="no\n")
    assert [path.read_text() for path in commands] == ["mine"] * 3


def choose_version(box):
    for version, installed in ("latest", NEWEST), ("stable", OLD), ("2.1.350", "2.1.350"):
        out = box.run("sh", CHECKOUT / "install.sh", CLAUDE_VERSION=version)
        assert f"Code Version — {installed}" in out
        assert f"CLAUDE_VERSION={version}" in box.conf()
    assert "must be X.Y.Z" in box.run("sh", CHECKOUT / "install.sh", code=1, CLAUDE_VERSION="1.2")


def help_and_version(box):
    assert "lock-pin" in box.ct("--help")
    assert VERSION in box.run(box.prefix / "bin/claux", "-v")


def unknown_command(box):
    box.ct("nonsense", code=2)


def changelog(box):
    text = (CHECKOUT / "CHANGELOG.md").read_text()
    assert box.ct("--changelog") == text
    shown = re.sub(r"\033\[[0-9;]*m", "", render(text, 48))
    assert VERSION in shown and "`" not in shown
    assert max(map(len, shown.splitlines())) <= 48


def menu_needs_terminal(box):
    box.ct("menu", code=1)


def menu(box):
    fd, terminal = pty.openpty()
    proc = subprocess.Popen(
        [box.prefix / "bin/claude-termux"], env=box.env(NO_COLOR="1"), cwd=box.home,
        stdin=terminal, stdout=terminal, stderr=terminal, start_new_session=True,
    )
    os.close(terminal)
    out = ""

    def wait_for(text):
        nonlocal out
        end = time.time() + 20
        while text not in out:
            assert select.select([fd], [], [], end - time.time())[0], f"never showed {text!r}, but {out!r}"
            out += os.read(fd, 4096).decode(errors="replace")
        out = out.partition(text)[2]

    wait_for("Start Claude Code")
    wait_for("Opens Claude in this folder")
    os.write(fd, b"\033[B")
    wait_for("lock or unlock")
    os.write(fd, b"3")
    wait_for("Action - Doctor")
    wait_for("Press Enter")
    os.write(fd, b"\r")
    wait_for("Tests every part")
    os.write(fd, b"q")
    assert proc.wait(20) == 0
    os.close(fd)


def doctor(box):
    assert "[Action - Doctor]" in box.ct("doctor")
    claude = box.debian / "root/.local/bin/claude"
    claude.rename(box.path / "claude")
    assert "problems found: 1" in box.ct("doctor", code=1)
    (box.path / "claude").rename(claude)


def device(box):
    assert "[Action - Device]" in box.ct("device", CLAUDE_TERMUX_NET_TEST="0")


def failure_message(box):
    assert re.search(r"Burnt after \d+s \[Action - Style\]", box.ct("style", "nonsense", code=1))


def new_version(box):
    assert NEWEST in box.ct("new-version")


def update_same_version(box):
    assert "Newest already" in box.ct("update")
    assert "proot-distro" not in box.calls()


def lock_survives_update(box):
    box.ct("lock-pin", OLD)
    assert "[Action - Update]" in box.ct("update", REMOTE="99.0.0")
    assert f"CLAUDE_VERSION={OLD}" in box.conf()
    assert "DISABLE_AUTOUPDATER=1" in box.launcher()


def lock_rejects_junk(box):
    box.ct("lock-pin", "latest", code=1)
    box.ct("lock-pin", "1.2", code=1)
    assert f"CLAUDE_VERSION={OLD}" in box.conf()


def fix(box):
    claude = box.debian / "root/.local/bin/claude"
    claude.unlink()
    out = box.ct("fix")
    assert "[Action - Fix]" in out and claude.exists()


def unlock(box):
    assert f"lock-pin {OLD}" in box.ct("unlock-pin")
    assert "CLAUDE_VERSION=latest" in box.conf()
    assert "DISABLE_AUTOUPDATER" not in box.launcher()
    box.ct("unlock-pin")
    assert "claude.ai/install.sh" not in box.calls()


def clean_asks_per_version(box):
    (box.cache / "a.deb").touch()
    (box.tmp / "claude-termux.Ab12Cd").mkdir()
    (box.tmp / "other").mkdir()
    box.ct("clean", answers="yes\n\n")
    assert sorted(path.name for path in box.versions.iterdir()) == [PIN, NEWEST]
    assert not (box.cache / "a.deb").exists()
    assert [path.name for path in box.tmp.iterdir()] == ["other"]


def style_and_undo(box):
    rcs = box.home / ".bashrc", box.debian / "root/.bashrc"
    for rc in rcs:
        rc.write_text("alias mine=1")
    colors = box.home / ".termux/colors.properties"
    box.ct("style")
    box.ct("style", "theme", "amoled")
    assert "background=#000000" in colors.read_text()
    for rc in rcs:
        assert rc.read_text().count("# >>> claude-termux style >>>") == 1
    box.ct("style", "undo")
    assert not colors.exists()
    for rc in rcs:
        assert rc.read_text() == "alias mine=1\n"


def uninstall(box):
    box.ct("uninstall", answers="no\n")
    assert (box.debian / "etc/os-release").exists()
    assert sorted(path.name for path in (box.prefix / "bin").iterdir()) == ["python3", "sh"]
    assert not (box.prefix / "etc/claude-termux.conf").exists()
    assert not box.share.exists()


def uninstall_everything(box):
    install(box)
    box.ct("uninstall", answers="yes\nyes\n")
    assert not box.debian.exists()
    assert "pkg uninstall -y proot-distro" in box.calls()


# the groups run at the same time, each in its own box; the checks in a group build on each other
GROUPS = [
    {
        "Script syntax": syntax,
        "Version numbers match": versions_match,
    },
    {
        "Fresh install": fresh_install,
        "shellcheck": shellcheck,
        "Install again skips the download": install_again,
        "Help and version": help_and_version,
        "Unknown command": unknown_command,
        "Changelog": changelog,
        "Menu refuses to run without a terminal": menu_needs_terminal,
        "Menu": menu,
    },
    {
        "Install for the health checks": install,
        "Doctor": doctor,
        "Device": device,
        "Failure message": failure_message,
        "New version lookup": new_version,
        "Fix reinstalls": fix,
    },
    {
        "Install for the version checks": install,
        "Update skips the same version": update_same_version,
        "Locked version survives an update": lock_survives_update,
        "lock-pin rejects bad versions": lock_rejects_junk,
        "Unlock, then skip when newest": unlock,
        "Clean asks for each version": clean_asks_per_version,
    },
    {
        "Install for the style checks": install,
        "Style and undo": style_and_undo,
        "Uninstall": uninstall,
        "Uninstall everything": uninstall_everything,
    },
    {
        "No network": no_network,
        "Commands that are not ours": not_ours,
        "CLAUDE_VERSION": choose_version,
    },
]


def attempt(out, test, *args):
    """Returns (passed, output)."""
    begin = time.time()
    try:
        test(*args)
        passed = True
    except Exception:
        traceback.print_exc(file=out)
        passed = False
    return passed, f"{out.getvalue()}({time.time() - begin:.1f}s)\n"


def run_group(checks):
    """Returns (name, passed, output) for each check."""
    results = []
    with tempfile.TemporaryDirectory(prefix="claude-termux-test.") as folder:
        box = Box(Path(folder))
        for name, test in checks.items():
            if name == "shellcheck" and not has("shellcheck"):
                results.append((name, None, "not installed (pkg install shellcheck)\n"))
                continue
            box.out = io.StringIO()
            results.append((name, *attempt(box.out, test, box)))
    return results


def report(log, name, passed, text):
    state = {None: "skipped", True: "ok", False: "FAILED"}[passed]
    entry = f"\n=== {name}: {state}\n{text}"
    for path in [log, LOGS / "error.log"] if passed is False else [log]:
        with open(path, "a") as f:
            f.write(entry)
    if passed is None:
        ui.warn(name, f"Skipped, {text.strip()}")
    elif passed:
        ui.ok(name, "Passed")
    else:
        ui.bad(name, "Failed")
    return passed


def real(out, *cmd):
    done = subprocess.run(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    out.write(done.stdout)
    assert done.returncode == 0, f"{cmd} failed"


def main():
    LOGS.mkdir(exist_ok=True)
    for name in "test.log", "error.log":
        (LOGS / name).write_text("")
    (LOGS / "device.log").unlink(missing_ok=True)

    results = []
    ui.start("Test")
    ui.block("Tests")
    ui.waiting("Running them")
    with ThreadPoolExecutor(len(GROUPS)) as pool:
        for done in as_completed([pool.submit(run_group, checks) for checks in GROUPS]):
            results += [report(LOGS / "test.log", *result) for result in done.result()]
            ui.waiting("Running the rest")

    if os.access(f"{os.environ.get('PREFIX')}/bin/claude-termux", os.X_OK):
        ui.block("This Phone")
        for name in "doctor", "device", "new-version", "--version":
            ui.waiting(name)
            out = io.StringIO()
            results.append(report(LOGS / "device.log", name, *attempt(out, real, out, "claude-termux", name)))
    else:
        ui.warn("This Phone", "Skipped, claude-termux is not installed here")

    failed = results.count(False)
    if failed:
        ui.failure(f"{failed} failed, {results.count(True)} passed, see {LOGS}/error.log")
    else:
        ui.success(f"All {results.count(True)} passed, logs in {LOGS}")
    return failed > 0


if __name__ == "__main__":
    sys.exit(main())
