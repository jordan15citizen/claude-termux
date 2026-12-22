"""Output helpers. CLAUDE.md describes the look."""

import contextlib
import os
import re
import subprocess
import sys
import textwrap
import time

COLS, CLR = 0, ""
if sys.stdout.isatty():
    COLS = os.get_terminal_size(sys.stdout.fileno()).columns or 80
    CLR = "\r\033[J"
if COLS and not os.environ.get("NO_COLOR"):
    ACCENT, DIM, BOLD, OFF = "\033[38;5;173m", "\033[90m", "\033[1m", "\033[0m"
    GREEN, YELLOW, RED = "\033[32m", "\033[33m", "\033[31m"
    HAT, FUR, BRIM = "\033[38;5;160m", "\033[97m", "\033[97;48;5;160m"
else:
    ACCENT = DIM = BOLD = OFF = GREEN = HAT = FUR = BRIM = ""
    YELLOW, RED = "! ", "✗ "

CHRISTMAS = time.localtime().tm_mon == 12

# every word has to work with -ed too, for success
VERBS = (
    "Baking Brewing Simmering Kneading Whisking Toasting Stirring Proofing Marinating Caramelizing "
    "Cooking Percolating Pondering Musing Noodling Tinkering Puttering Conjuring Hatching Moseying "
    "Booping Vibing Wandering Doodling Shuffling Untangling Crunching Combobulating Spelunking Sprouting".split()
)
VERB = VERBS[os.getpid() % len(VERBS)]
SPINNER = "·✢✶✻✽✻✶✢"

corner = " "
action = ""
# install.sh and update pass on when they started
began = float(os.environ.pop("CLAUDE_TERMUX_BEGAN", None) or time.time())


def start(name):
    """Name the running command, so it ends with success() or failure()."""
    global action, began
    if action:
        began = time.time()
    action = name


def put(text):
    print(text, end="", flush=True)


def wrap(indent, text):
    """Later lines are indented so they line up with the first."""
    if not COLS:
        return text
    lines = textwrap.wrap(text, max(COLS - indent, 10), break_on_hyphens=False)
    return ("\n" + " " * indent).join(lines)


def block(text, colour=ACCENT):
    global corner
    put(f"{CLR}\n{colour}●{OFF} {BOLD}{wrap(2, text)}{OFF}\n")
    corner = "⎿"


def line(colour, name, state, hint=""):
    global corner
    head, _, tail = wrap(5, f"{name} — {state}").partition(" —")
    state = tail.lstrip()
    gap = tail[: len(tail) - len(state)]
    put(f"{CLR}  {DIM}{corner}{OFF}  {head} {DIM}—{OFF}{gap}{colour}{state}{OFF}\n")
    corner = " "
    if hint:
        put(f"       {DIM}{wrap(7, hint)}{OFF}\n")


def info(name, state, hint=""):
    line("", name, state, hint)


def ok(name, state, hint=""):
    line(GREEN, name, state, hint)


def warn(name, state, hint=""):
    line(YELLOW, name, state, hint)


def bad(name, state, hint=""):
    line(RED, name, state, hint)


def closing(colour, lead, message):
    secs = int(time.time() - began)
    took = f"{secs // 60}m {secs % 60}s" if secs >= 60 else f"{secs}s"
    put(f"{CLR}\n{colour}✻{OFF} {DIM}{wrap(2, f'{lead} {took} [Action - {action}]')}{OFF}\n")
    put(f"  {DIM}⎿{OFF}  {colour}{wrap(5, message)}{OFF}\n")


def success(message):
    closing(GREEN, VERB.removesuffix("ing") + "ed for", message)


def failure(message):
    closing(RED, "Burnt after", message)


def die(message):
    with contextlib.redirect_stdout(sys.stderr):
        block("Failed", RED)
        put(f"  {DIM}⎿{OFF}  {wrap(5, message)}\n")
        if action:
            failure("Nothing served, the error is above")
    sys.exit(1)


def waiting(text):
    """Shown with "✻ Baking…" two lines below, until the next line replaces both."""
    if COLS:
        put(f"{CLR}\033[?7l\n\n{ACCENT}✻ {VERB}…{OFF}\033[2A\r  {DIM}{corner}  {text}…{OFF}\033[?7h")


def last_line(log):
    size = log.seek(0, os.SEEK_END)
    log.seek(max(0, size - 400))
    text = re.sub(r"\033\[[0-9;?]*[A-Za-z]", "", log.read().decode(errors="replace"))
    lines = [part for part in re.split(r"[\r\n]", text) if part.strip()]
    return lines[-1] if lines else ""


def busy(name, doing, done, cmd):
    """Run cmd behind a spinner and its latest output. True if it worked.

    cmd gets no stdin, so do not use this for anything that may ask a question.
    """
    if not COLS:
        info(name, doing)
        if subprocess.run(cmd, stdin=subprocess.DEVNULL).returncode:
            return False
        ok(name, done)
        return True
    import tempfile  # slow to load, and most commands do not need it

    with tempfile.TemporaryFile() as out:
        proc = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT)
        # own offset, so reading does not move where cmd writes
        with open(f"/proc/self/fd/{out.fileno()}", "rb") as log:
            begin, tick = time.time(), 0
            while proc.poll() is None:
                if tick % 5 == 0:
                    last = last_line(log)
                put(
                    f"\r\033[?7l\033[K  {DIM}{corner}{OFF}  {name} {DIM}— {doing}…\n"
                    f"\033[K       {last}{OFF}\n\033[K\n"
                    f"\033[K{ACCENT}{SPINNER[tick % 8]} {VERB}… {DIM}({int(time.time() - begin)}s, ctrl+c to stop){OFF}"
                    "\033[?7h\033[3A\r"
                )
                tick += 1
                time.sleep(0.2)
            if proc.returncode == 0:
                ok(name, done)
                return True
            bad(name, f"Failed, exit code {proc.returncode}")
            log.seek(0)
            for text in log.read().decode(errors="replace").replace("\r", "").splitlines()[-15:]:
                put(f"       {wrap(7, text)}\n")
    return False


def ask():
    """True only if the answer is yes."""
    global began
    put(f'     Type "yes" to remove, Enter to keep\n     {ACCENT}›{OFF} ')
    asked = time.time()
    try:
        with open("/dev/tty") as tty:
            answer = tty.readline()
    except OSError:
        answer = sys.stdin.readline()
    began += time.time() - asked
    return answer.strip() == "yes"
