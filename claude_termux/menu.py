"""Full-screen menu, drawn with escape codes; read with keys, taps and swipes.

It only starts the commands of claude-termux. Logic belongs in those.
"""

import os
import re
import select
import signal
import subprocess
import sys
import termios

from . import ui
from .style import our_theme
from .system import HOME, PACKAGE, VERSION, rootfs, settings
from .ui import ACCENT, BOLD, BRIM, CHRISTMAS, DIM, FUR, GREEN, HAT, OFF

if os.environ.get("NO_COLOR"):
    BAR, YELLOW, RED = "\033[7m", "", ""
    BOLD, OFF = "\033[1m", "\033[0m"
else:
    BAR, YELLOW, RED = "\033[1;38;5;16;48;5;173m", ui.YELLOW, ui.RED

# a group name, or (id, label, about); the last item is the way out
MAIN = [
    "Claude Code",
    ("here", "Start Claude Code", "Opens Claude in this folder"),
    ("version", "Claude Code version", "Check for a newer one, lock or unlock"),
    "Health",
    ("doctor", "Check my install", "Tests every part, prints any fix"),
    ("device", "Check my phone", "Memory, storage, chip and network"),
    ("fix", "Fix problems", "Checks, then reinstalls if broken"),
    ("clean", "Free up space", "Clears downloads you no longer need"),
    "Look",
    ("style", "Prettier terminal", "Colours, prompt and nicer tools"),
    "claude-termux",
    ("update", "Update", "Gets the newest claude-termux"),
    ("--changelog", "What's new", "Changes in each release"),
    ("uninstall", "Uninstall", "Asks first"),
    ("quit", "Quit", "Back to the shell"),
]
BACK = ("back", "Back", "Return to the main menu")
VERSIONS = [
    "Claude Code version",
    ("new-version", "Check for a newer one", "Compares your version with npm"),
    ("lock-pin", "Lock", "Stay on the version you have"),
    ("unlock-pin", "Unlock", "Get the newest, update by itself"),
    BACK,
]
UNINSTALL = [
    "Uninstall claude-termux?",
    ("keep", "Keep it", "Nothing is removed"),
    ("uninstall", "Uninstall", "Removes it; asks about Debian"),
    BACK,
]


def styles():
    def label(text, theme):
        return text + (" (in use)" if our_theme() == theme else "")

    return [
        "Look",
        ("all", "Everything", "Prompt, tools and dark colours"),
        ("theme", label("Catppuccin Mocha", "catppuccin-mocha"), "Dark blue-grey, soft colours"),
        ("theme amoled", label("AMOLED black", "amoled"), "True black, same soft colours"),
        ("undo", "Undo all styling", "Back to how Termux looked before"),
        BACK,
    ]


def memory():
    with open("/proc/meminfo") as f:
        kb = {name: int(value) for name, value, *_ in map(str.split, f)}
    total = kb["MemTotal:"]
    used = total - kb["MemAvailable:"]
    cells = int(10 * used / total + 0.5)
    return f"{ACCENT}{'━' * cells}{DIM}{'─' * (10 - cells)}{OFF} {used / 1024**2:.1f} / {total / 1024**2:.1f} GB"


class Menu:
    def __init__(self):
        self.saved = termios.tcgetattr(0)
        self.resized = False
        self.read_status()

    def enter(self):
        mode = termios.tcgetattr(0)
        mode[0] &= ~termios.ICRNL
        mode[3] &= ~(termios.ICANON | termios.ECHO | termios.ISIG)
        termios.tcsetattr(0, termios.TCSADRAIN, mode)
        ui.put("\033[?1049h\033[?25l\033[?7l\033[?1000h\033[?1006h")
        signal.signal(signal.SIGWINCH, self.on_resize)

    def leave(self):
        signal.signal(signal.SIGWINCH, signal.SIG_DFL)
        ui.put("\033[?1006l\033[?1000l\033[?7h\033[?25h\033[?1049l")
        termios.tcsetattr(0, termios.TCSADRAIN, self.saved)

    def on_resize(self, *_):
        self.resized = True

    def read_status(self):
        pin = settings().get("CLAUDE_VERSION", "")
        root = rootfs()
        link = root and root / "root/.local/bin/claude"
        installed = os.path.basename(os.readlink(link)) if link and link.is_symlink() else ""
        self.face, self.mouth = "^ ^" if CHRISTMAS else "• •", "ᴗ"
        if not installed:
            self.face, self.mouth = "x x", "_"
            self.claude = f"{RED}●{OFF} not installed"
        elif pin in ("latest", "stable"):
            self.claude = f"{GREEN}●{OFF} {installed} {DIM}unlocked{OFF}"
        elif pin == installed:
            self.claude = f"{GREEN}●{OFF} {installed} {DIM}locked{OFF}"
        else:
            self.face, self.mouth = "• •", "o"
            self.claude = f"{YELLOW}●{OFF} {installed}, pinned to {pin or 'nothing'}"
        self.memory = memory()
        self.folder = re.sub(rf"^{re.escape(str(HOME))}(?=/|$)", "~", os.getcwd())

    def card(self, width, hat):
        def row(text):
            return f"{DIM}│{OFF} {text}\033[{width}G{DIM}│{OFF}\033[K"

        if width >= 46:
            top = f"{BRIM}▄▄▄▄▄{OFF}  " if hat else f"{ACCENT}╭───╮{OFF}  "
            phone = [
                top,
                f"{ACCENT}│{OFF}{self.face}{ACCENT}│{OFF}  ",
                f"{ACCENT}│{OFF} {self.mouth} {ACCENT}│{OFF}  ",
                f"{ACCENT}╰┬─┬╯{OFF}  ",
            ]
            room = width - 20
        else:
            phone = ["", "  ", "  ", "  "]
            room = width - 15
        folder, cut = self.folder, ""
        while len(folder) > room and "/" in folder:
            folder, cut = folder.partition("/")[2], "…/"
        rule = "─" * (width - 2)
        lines = [f"{DIM}╭{rule}╮{OFF}"]
        if hat:
            lines.append(row(f" {HAT}▟█▙{FUR}●{OFF}  {HAT}Merry{OFF} {GREEN}Christmas!{OFF}"))
        return lines + [
            row(f"{phone[0]}{ACCENT}✻{OFF} {BOLD}claude-termux{OFF}\033[{width - len(VERSION) - 1}G{DIM}{VERSION}{OFF}"),
            row(f"{phone[1]}{DIM}Claude{OFF}  {self.claude}"),
            row(f"{phone[2]}{DIM}Folder{OFF}  {cut}{folder}"),
            row(f"{phone[3]}{DIM}Memory{OFF}  {self.memory}"),
            f"{DIM}╰{rule}╯{OFF}",
        ]

    def draw(self, items, selected):
        """Drops the card, then the blank lines, then the group names as the screen gets shorter."""
        columns, rows = os.get_terminal_size()
        rows = rows or 24
        width, bar_end = columns, f"\033[K{OFF}"
        if not 0 < columns <= 60:
            width, bar_end = 60, f"\033[K\033[61G{OFF}\033[K"
        count = sum(not isinstance(item, str) for item in items)
        groups = len(items) - count
        spare = rows - count - 3
        if spare >= groups + 5:
            hat = CHRISTMAS and width >= 46 and spare >= groups + 6
            lines = self.card(width, hat)
            spare -= len(lines) - 1
        else:
            lines = [f" {ACCENT}✻{OFF} {BOLD}claude-termux{OFF} {DIM}{VERSION}{OFF}  {self.claude}"]
        heads = spare >= groups
        gaps = spare >= groups * 2 + 1

        room = max(rows - 3, 1)
        first = max(selected - room + 1, 1)
        self.hits = {}
        n = 0
        for item in items:
            if isinstance(item, str):
                if gaps:
                    lines.append("")
                if heads:
                    lines.append(f" {ACCENT}{item}{OFF}")
                continue
            n += 1
            if not first <= n < first + room:
                continue
            key = "q" if n == count else n % 10
            if n == selected:
                about = item[2]
                lines.append(f"{BAR} › {key}  {item[1]}{bar_end}")
            else:
                lines.append(f"   {DIM}{key}{OFF}  {item[1]}")
            self.hits[len(lines)] = n
        if gaps:
            lines.append("")
        lines.append(f" {about}")
        lines.append(f" {DIM}tap, press a number, or ↑↓ and Enter{OFF}")
        ui.put("\033[H" + "\n".join("\033[K" + line for line in lines) + "\033[J")

    def choose(self, items, selected=1):
        """Returns the number and id of the picked item."""
        choices = [item for item in items if not isinstance(item, str)]
        count = len(choices)
        while True:
            self.resized = False
            self.draw(items, selected)
            # a resize does not interrupt select, hence the timeout
            while not select.select([0], [], [], 0.5)[0]:
                if self.resized:
                    self.resized = False
                    self.draw(items, selected)
            keys = os.read(0, 4096).decode("latin-1")
            if not keys:
                return count, choices[-1][0]
            picked = None
            while keys and not picked:
                step = 0
                if mouse := re.match(r"\033\[<(\d+);\d+;(\d+)([Mm])", keys):
                    keys = keys[mouse.end():]
                    button, row, kind = mouse.groups()
                    if button == "0" and kind == "m":
                        picked = self.hits.get(int(row))
                    elif button == "64" and selected > 1:
                        selected -= 1
                    elif button == "65" and selected < count:
                        selected += 1
                    continue
                if arrow := re.match(r"\033[\[O]([AB])", keys):
                    step = -1 if arrow[1] == "A" else 1
                    keys = keys[arrow.end():]
                elif keys[0] in "q\x03" or keys == "\033":
                    picked = count
                elif keys[0] == "\033":
                    break
                else:
                    key, keys = keys[0], keys[1:]
                    if key in "\r ":
                        picked = selected
                    elif key in "kj":
                        step = -1 if key == "k" else 1
                    elif key.isdigit() and (int(key) or 10) < count:
                        picked = int(key) or 10
                selected = (selected - 1 + step) % count + 1
            if picked:
                return picked, choices[picked - 1][0]

    def run(self, *args, pause=True):
        self.leave()
        # ctrl-c stops the command, not the menu
        signal.signal(signal.SIGINT, lambda *_: None)
        subprocess.run([sys.executable, "-IS", str(PACKAGE), *args])
        signal.signal(signal.SIGINT, signal.default_int_handler)
        if pause:
            ui.put(f"\n{DIM}Press Enter to go back to the menu.{OFF} ")
            try:
                sys.stdin.readline()
            except KeyboardInterrupt:
                pass

    def submenu(self, items, *command):
        selected = 1
        while True:
            selected, picked = self.choose(items(), selected)
            if picked == "back":
                return
            self.run(*command, *picked.split())
            self.read_status()
            self.enter()

    def loop(self):
        selected = 1
        while True:
            selected, picked = self.choose(MAIN, selected)
            if picked == "quit":
                return
            if picked == "version":
                self.submenu(lambda: VERSIONS)
            elif picked == "style":
                self.submenu(styles, "style")
            elif picked == "uninstall":
                if self.choose(UNINSTALL)[1] == "uninstall":
                    self.run("uninstall", pause=False)
                    return
            else:
                # less already waited for a key
                self.run(picked, pause=picked != "--changelog")
                if picked == "update":
                    # the files of this program may be new
                    os.execv(sys.executable, [sys.executable, "-IS", str(PACKAGE), "menu"])
                self.read_status()
                self.enter()


def show():
    if not (sys.stdin.isatty() and sys.stdout.isatty()):
        print("claude-termux: the menu needs a terminal; see claude-termux --help", file=sys.stderr)
        return 1
    menu = Menu()
    menu.enter()
    try:
        menu.loop()
    finally:
        menu.leave()
    return 0
