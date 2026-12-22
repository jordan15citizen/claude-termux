"""Makes the terminal prettier. Opt-in, and `style undo` reverses it.

Mechanism: config and package changes only (class b). Adds one marked block to
~/.bashrc (Debian and Termux) and ~/.zshrc (Termux, if you use zsh), writes
~/.config/claude-termux/, installs packages with apt or pkg, and writes
~/.termux/colors.properties (an existing one is backed up).
No loader, library or Claude Code binary is touched.
"""

import re
import shutil
import subprocess

from . import ui
from .system import COLORS, FILES, HOME, debian_installed, has, in_termux, login, output, rootfs, run

USAGE = """\
claude-termux style [all|prompt|tools|termux|theme] [THEME]    default: all
claude-termux style undo

  prompt  starship prompt in Debian (Catppuccin Mocha, no Nerd Font needed)
  tools   eza, bat and zoxide in Debian, behind ls/ll/la/tree, cat and z
  termux  the same prompt and tools in Termux's own shell (bash and zsh), via pkg
  theme   Termux colours (~/.termux/colors.properties). THEME is catppuccin-mocha
          (default) or amoled (true black background, same text colours)
"""
THEMES = "catppuccin-mocha", "amoled"
PROMPT, TOOLS = ["starship"], ["eza", "bat", "zoxide"]
MARK = "# claude-termux style: "
BEGIN, END = "# >>> claude-termux style >>>", "# <<< claude-termux style <<<"
LOAD = '[ -f "$HOME/.config/claude-termux/style.sh" ] && . "$HOME/.config/claude-termux/style.sh"'


def remove_block(rc):
    if rc.exists():
        old = rc.read_text(errors="surrogateescape")
        new = re.sub(rf"^{BEGIN}\n.*?^{END}\n?", "", old, flags=re.M | re.S)
        if new != old:
            rc.write_text(new, errors="surrogateescape")


def add_block(rc):
    remove_block(rc)
    text = rc.read_text(errors="surrogateescape") if rc.exists() else ""
    if text and not text.endswith("\n"):
        text += "\n"
    rc.write_text(f"{text}{BEGIN}\n{LOAD}\n{END}\n", errors="surrogateescape")


def add_files(home):
    config = home / ".config/claude-termux"
    config.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(FILES / "style-shell.sh", config / "style.sh")
    shutil.copyfile(FILES / "style-starship.toml", config / "starship.toml")


def remove_files(home):
    config = home / ".config/claude-termux"
    for name in "style.sh", "starship.toml":
        (config / name).unlink(missing_ok=True)
    if config.is_dir() and not any(config.iterdir()):
        config.rmdir()


def debian_home():
    if not has("proot-distro"):
        ui.die("proot-distro is not installed. Run the claude-termux installer first.")
    if not debian_installed():
        ui.die("Debian is not installed. Run the claude-termux installer first.")
    root = rootfs()
    if not root:
        ui.die("could not find Debian's files. Run: claude-termux doctor")
    return root / "root"


def style_debian(packages):
    home = debian_home()
    ui.block("Debian Shell")
    ui.waiting("Looking for the packages")
    script = f"for p in {' '.join(packages)}; do dpkg -s $p >/dev/null 2>&1 || echo $p; done"
    missing = (output(*login("sh", "-c", script)) or "").split()
    apt = login("env", "DEBIAN_FRONTEND=noninteractive", "apt-get")
    if missing and not ui.busy("Package List", "Updating", "Updated", [*apt, "update", "-y"]):
        ui.die("could not update the package list")
    # One at a time: a package missing from this Debian release must not block the others.
    for name in missing:
        if not ui.busy(name, "Installing", "Installed", [*apt, "install", "-y", "--no-install-recommends", name]):
            ui.warn(name, "Skipped")
    add_files(home)
    add_block(home / ".bashrc")
    ui.ok("Style", "On")
    ui.info("To See It", "proot-distro login debian")


def undo_debian():
    home = debian_home()
    ui.block("Debian Shell")
    remove_block(home / ".bashrc")
    remove_files(home)
    ui.ok("Style", "Removed")
    ui.info("Packages", "Kept")


def style_termux():
    packages = PROMPT + TOOLS
    missing = [name for name in packages if output("dpkg", "-s", name) is None]
    failed = []
    if missing:
        ui.block("Installing Termux Tools")
        failed = [name for name in missing if subprocess.run(["pkg", "install", "-y", name]).returncode]
    ui.block("Termux Shell")
    for name in packages:
        if name in failed:
            ui.warn(name, "Could not install it")
        else:
            ui.ok(name, "Installed")
    add_files(HOME)
    add_block(HOME / ".bashrc")
    # Termux's zsh is a separate package
    if (HOME / ".zshrc").exists() or has("zsh"):
        add_block(HOME / ".zshrc")
    ui.ok("Style", "On")
    ui.info("To See It", "Open a new session")


def undo_termux():
    ui.block("Termux Shell")
    remove_block(HOME / ".bashrc")
    remove_block(HOME / ".zshrc")
    remove_files(HOME)
    ui.ok("Style", "Removed")
    ui.info("Packages", "Kept")


def our_theme():
    """The name of the theme in use, or None if the colours are not ours."""
    if COLORS.exists():
        for line in COLORS.read_text(errors="replace").splitlines():
            if line.startswith(MARK):
                return line.removeprefix(MARK)
    return None


def backup_of_colors():
    return COLORS.with_name(COLORS.name + ".claude-termux.bak")


def restore_colors():
    COLORS.unlink()
    ui.ok("Colours", "Removed")
    if backup_of_colors().exists():
        backup_of_colors().rename(COLORS)
        ui.ok("Old Colours", "Restored")


def style_theme(theme):
    ui.block("Colours")
    COLORS.parent.mkdir(parents=True, exist_ok=True)
    if COLORS.exists() and not our_theme():
        backup, n = backup_of_colors(), 0
        while backup.exists():
            n += 1
            backup = COLORS.with_name(f"{COLORS.name}.claude-termux.bak.{n}")
        COLORS.rename(backup)
        ui.info("Old Colours", f"Kept in {backup}")
    shutil.copyfile(FILES / f"style-colors-{theme}.properties", COLORS)
    ui.ok("Theme", theme)
    ui.info("Background", re.search(r"^background=(.*)", COLORS.read_text(), re.M)[1])
    if has("termux-reload-settings"):
        run("termux-reload-settings")
    else:
        ui.warn("Reload", "Swipe Termux away from Recents and reopen it")
    if theme == "amoled":
        ui.info("Not Black?", "Termux:Styling or a Claude Code theme may be overriding it")


def undo_theme():
    ui.block("Colours")
    if our_theme():
        restore_colors()
        if has("termux-reload-settings"):
            run("termux-reload-settings")
    else:
        ui.info("Theme", "None of ours")


def style(what="all", theme=THEMES[0]):
    if what in ("-h", "--help", "help"):
        ui.put(USAGE)
        return
    if not in_termux():
        ui.die("run this inside Termux.")
    if theme not in THEMES:
        ui.die(f"unknown theme '{theme}' (use: {', '.join(THEMES)})")
    if what == "undo":
        undo_termux()
        undo_theme()
        if has("proot-distro") and debian_installed():
            undo_debian()
        ui.success("Back to the plain recipe")
        return
    if what == "all":
        style_debian(PROMPT + TOOLS)
        style_termux()
        style_theme(theme)
    elif what == "prompt":
        style_debian(PROMPT)
    elif what == "tools":
        style_debian(TOOLS)
    elif what == "termux":
        style_termux()
    elif what == "theme":
        style_theme(theme)
    else:
        ui.die(f"unknown option '{what}' (use: all, prompt, tools, termux, theme, undo)")
    ui.success("Nicely decorated")
