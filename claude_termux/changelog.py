"""Shows CHANGELOG.md. Knows only the Markdown used there."""

import re
import subprocess

from . import ui
from .system import ROOT, has
from .ui import ACCENT, BOLD, DIM, OFF


def fill(text, indent, width):
    """Wrap text with `code`, **bold** and links; colours take no room."""
    text = re.sub(r"\[([^]]*)\]\([^)]*\)", r"\1", text)
    lines, column, style = [""], indent, ""
    code = strong = False
    for word in text.split():
        shown, size, before = "", 0, style
        for part in re.split(r"(`|\*\*)", word):
            if part == "`":
                code = not code
            elif part == "**" and not code:
                strong = not strong
            else:
                shown += part
                size += len(part)
                continue
            style = ACCENT if code else BOLD if strong else ""
            shown += OFF + style
        if column > indent and column + 1 + size > width:
            # less drops colours at the end of a line
            lines[-1] += OFF
            lines.append(" " * indent + before)
            column = indent
        elif column > indent:
            lines[-1] += " "
            column += 1
        lines[-1] += shown
        column += size
    return "\n".join(lines) + OFF


def render(text, width):
    out = []
    for part in re.split(r"\n(?=\n|- |#)", text):
        part = part.strip("\n")
        if part.startswith("# "):
            out.append(f"\n{ACCENT}✻{OFF} {BOLD}{part[2:]}{OFF}")
        elif part.startswith("## "):
            name, _, date = part[3:].partition(" - ")
            out.append(f"\n  {ACCENT}{BOLD}{name.strip('[]')}{OFF}{DIM}{date and '  ' + date}{OFF}")
            out.append(f"  {DIM}{'─' * (width - 2)}{OFF}")
        elif part.startswith("### "):
            out.append(f"\n  {BOLD}{part[4:]}{OFF}")
        elif part.startswith("- "):
            out.append(f"  {ACCENT}•{OFF} {fill(part[2:], 4, width)}")
        elif part:
            out.append(f"\n  {fill(part, 2, width)}")
    return "\n".join(out) + "\n"


def show():
    text = (ROOT / "CHANGELOG.md").read_text()
    if not ui.COLS:
        ui.put(text)
        return
    text = render(text, min(ui.COLS, 80))
    if has("less"):
        subprocess.run(["less", "-R", "-Ps" + "swipe or arrows to scroll, q to close"], input=text.encode())
    else:
        ui.put(text)
