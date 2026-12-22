"""Sets up Claude Code in Debian and the commands in Termux. Safe to run again."""

import os
import re
import shutil
import subprocess
import tempfile

from . import ui
from .system import (
    CLAUDE, CONF, DISTRO, FILES, MARKER, PREFIX, REPO, ROOT, SHARE, TMP, VERSION, VERSION_RE,
    debian_installed, find_version, has, in_termux, is_ours, login, npm_versions, output, settings,
)

# Pinned to a build seen working, because some builds crash on arm64 under PRoot
# (2.1.347 to 2.1.353: oven-sh/bun#50912, anthropics/claude-code#117449).
# 2.1.355 works on the maintainer's phone (2026-12-22) but is not confirmed to
# contain the fix. If it crashes: CLAUDE_VERSION=2.1.346
DEFAULT_VERSION = "2.1.355"
INSTALLER = "https://claude.ai/install.sh"
PACKAGES = "curl ca-certificates git ripgrep"


def choose_version(version, keep):
    """KEEP_PIN=1 marks a version chosen with lock-pin or unlock-pin. It outlives
    updates until another CLAUDE_VERSION is asked for."""
    conf = settings()
    saved = conf.get("CLAUDE_VERSION", "")
    version = version or os.environ.get("CLAUDE_VERSION", "")
    if conf.get("KEEP_PIN") == "1" and version in ("", saved):
        version, keep = saved, True
    version = version or DEFAULT_VERSION
    if version not in ("latest", "stable") and not re.fullmatch(VERSION_RE, version):
        ui.die(f"CLAUDE_VERSION must be X.Y.Z, 'stable' or 'latest' (got '{version}')")
    return version, keep


def setup_proot():
    if has("proot-distro"):
        ui.block("Setup")
    else:
        ui.block("Installing PRoot-Distro")
        if subprocess.run(["pkg", "install", "-y", "proot-distro"]).returncode:
            ui.die("could not install proot-distro (try: pkg update)")
        ui.block("Setup")
    ui.ok("PRoot-Distro", "Installed")

    ui.waiting("Looking for Debian")
    if not debian_installed():
        ui.block("Installing Debian (a few hundred MB)")
        if subprocess.run(["proot-distro", "install", DISTRO]).returncode:
            ui.die(
                f"could not install {DISTRO}. If it says the container exists or is incomplete, check "
                f"'proot-distro list' and, only if it is broken, 'proot-distro remove {DISTRO}' then re-run."
            )
        ui.block("Setup")
    ui.ok("Debian", "Installed")


def setup_debian(version):
    """Returns the version of Claude Code that is installed afterwards."""
    ui.waiting("Looking inside Debian")
    found = output(*login("sh", "-c", (
        f"for p in {PACKAGES}; do dpkg -s $p >/dev/null 2>&1 || echo missing $p; done; "
        f"[ ! -x {CLAUDE} ] || {CLAUDE} --version 2>/dev/null; :"
    )))
    if found is None:
        ui.die("Debian does not start. For a full check run: claude-termux doctor")
    missing = re.findall(r"^missing (\S+)", found, re.M)
    installed = find_version(found)

    if missing:
        # no update or upgrade unless a package is missing
        script = f"apt-get update -y && apt-get install -y --no-install-recommends {' '.join(missing)}"
        cmd = login("env", "DEBIAN_FRONTEND=noninteractive", "sh", "-c", script)
        if not ui.busy("Debian Packages", "Installing", "Installed", cmd):
            ui.die("could not install the Debian packages")
    else:
        ui.ok("Debian Packages", "Installed")

    want = version
    if version in ("latest", "stable"):
        ui.waiting(f"Asking npm for the {version} version")
        # without an answer the official installer decides
        want = npm_versions().get(version)
    if not installed or installed != want or os.environ.get("CLAUDE_FORCE"):
        installed = install_claude(version)
    else:
        ui.ok("Claude Code", "Installed")

    # one fix per file, run in name order. See CONTRIBUTING.md.
    for patch in sorted((ROOT / "patches").glob("*.sh")):
        cmd = login("env", f"CLAUDE_VERSION={version}", "sh", f"/mnt/{patch.name}", bind=patch.parent)
        if not ui.busy(f"Patch {patch.stem}", "Applying", "Applied", cmd):
            ui.die(f"patch {patch.stem} failed")
    return installed


def install_claude(version):
    with tempfile.TemporaryDirectory(prefix="claude-termux.", dir=TMP) as tmp:
        # Download first, then run: a failed download must not be piped into bash.
        ui.waiting("Downloading the official Claude installer")
        if output("curl", "-fsSL", "-o", f"{tmp}/claude-installer", INSTALLER) is None:
            ui.die(f"could not download {INSTALLER}")
        args = [] if version == "latest" else [version]
        cmd = login("bash", "/mnt/claude-installer", *args, bind=tmp)
        if not ui.busy("Claude Code", "Installing", "Installed", cmd):
            ui.die("the official Claude installer failed. For a full check run: claude-termux doctor")
    ui.waiting("Starting Claude Code")
    installed = find_version(output(*login(CLAUDE, "--version")))
    if not installed:
        ui.die(f"{CLAUDE} does not start after the install")
    return installed


def write_command(path, text):
    # a new file, because sh may still be reading the old one
    new = path.with_name(path.name + ".new")
    new.write_text(text)
    new.chmod(0o755)
    new.replace(path)


def write_launchers(pinned):
    env = "DISABLE_AUTOUPDATER=1" if pinned else ""
    shell = f"#!{PREFIX}/bin/sh\n"

    claude = PREFIX / "bin/claude"
    if os.path.lexists(claude) and not is_ours(claude):
        backup, n = claude.with_name("claude.bak"), 0
        while os.path.lexists(backup):
            n += 1
            backup = claude.with_name(f"claude.bak.{n}")
        claude.rename(backup)
        ui.warn("Old claude Command", f"Moved to {backup}")
    write_command(claude, (
        f"{shell}# {MARKER} (generated by install.sh; re-run it to regenerate)\n"
        f'exec proot-distro login {DISTRO} --shared-tmp -- env {env} {CLAUDE} "$@"\n'
    ))

    here = (FILES / "claude-here.in").read_text()
    for name, value in ("PREFIX", str(PREFIX)), ("DISTRO", DISTRO), ("ENVARGS", env):
        here = here.replace(f"@{name}@", value)
    manage = (
        f"{shell}# {MARKER}: claude-termux (generated by install.sh; re-run it to regenerate)\n"
        f'exec "{PREFIX}/bin/python3" -IS "{SHARE}/claude_termux" "$@"\n'
    )
    for name, text in ("claude-here", here), ("claude-termux", manage):
        path = PREFIX / "bin" / name
        if os.path.lexists(path) and not is_ours(path):
            ui.warn(name, f"Left alone, {path} is not ours")
        else:
            write_command(path, text)

    claux = PREFIX / "bin/claux"
    if not os.path.lexists(claux):
        claux.symlink_to("claude-termux")
    elif not (claux.is_symlink() and os.readlink(claux) == "claude-termux"):
        ui.warn("claux", f"Left alone, {claux} is not ours")
        return "claude-termux"
    return "claux"


def copy_program():
    """Keep a copy, so the claude-termux command works without a checkout."""
    if ROOT == SHARE:
        return
    new = SHARE.with_name("claude-termux.new")
    shutil.rmtree(new, ignore_errors=True)
    new.mkdir(parents=True)
    for name in "claude_termux", "patches":
        shutil.copytree(ROOT / name, new / name, ignore=shutil.ignore_patterns("__pycache__"))
    for name in "VERSION", "CHANGELOG.md":
        shutil.copy(ROOT / name, new)
    if (SHARE / "lib/menu.sh").exists():
        # the menu of 0.10 and older starts this file again after an update
        (new / "lib").mkdir()
        (new / "lib/menu.sh").write_text('exec "$1" menu\n')
    shutil.rmtree(SHARE, ignore_errors=True)
    new.rename(SHARE)


def install(version=None, keep=False):
    if not in_termux():
        ui.die("this must run inside Termux. Install Termux from F-Droid or GitHub, not the Play Store.")
    first = "CLAUDE_VERSION" not in settings()
    version, keep = choose_version(version, keep)
    pinned = version not in ("latest", "stable")

    setup_proot()
    installed = setup_debian(version)
    menu = write_launchers(pinned)
    copy_program()

    repo = os.environ.get("CLAUDE_TERMUX_REPO") or settings().get("REPO") or REPO
    CONF.parent.mkdir(parents=True, exist_ok=True)
    CONF.write_text(
        f"CLAUDE_VERSION={version}\nDISTRO={DISTRO}\nCLAUDE_TERMUX_VERSION={VERSION}\nREPO={repo}\n"
        + ("KEEP_PIN=1\n" if keep else "")
    )

    ui.block("Claude Code / Claude-Termux", ui.GREEN)
    ui.info("Code Version", installed)
    ui.info("Termux Version", VERSION)
    ui.info("Updates", "Off" if pinned else "On")
    if first:
        ui.block("Commands")
        ui.info("claude", "Claude Code in Debian")
        ui.info("claude-here", "Claude Code in the folder you are in")
        ui.info(menu, "The menu")

        ui.block("Next")
        ui.info("Log In", "Run claude, open the link it prints, paste the code back")
        ui.info("Your Files", "cd into a Termux folder, then run claude-here")
        ui.info("Long Sessions", "Run termux-wake-lock first")
        ui.info("Xiaomi, Redmi, POCO", "Settings > Apps > Termux > Battery > No restrictions")
        ui.info("Problems", "Run claude-termux doctor")
    ui.success("Fresh out of the oven, run claude")
