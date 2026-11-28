#!/usr/bin/env python3
"""Add or remove the boot handoff block in the user's Hyprland autostart.

~/.config/hypr/autostart.lua belongs to the user, so only the lines between
our markers ever change: add replaces them (or appends the block at the end),
remove takes them out. Everything else, comments and blank lines included,
stays byte for byte. The file is replaced atomically and keeps its mode.

Usage: hypr-block.py add FILE BLOCK | hypr-block.py remove FILE
"""

import os
from pathlib import Path
import sys
import tempfile

START = "-- omarchy-ttfx-bootloader:start"
END = "-- omarchy-ttfx-bootloader:end"


def fail(message):
    print(f"hypr-block: {message}", file=sys.stderr)
    sys.exit(1)


def without_ours(text):
    kept = []
    inside = False
    for line in text.splitlines(keepends=True):
        marker = line.strip()
        if marker == START:
            if inside:
                fail("nested handoff block markers")
            inside = True
        elif marker == END:
            if not inside:
                fail("handoff block end marker without a start")
            inside = False
        elif not inside:
            kept.append(line)
    if inside:
        fail("handoff block start marker without an end")
    return "".join(kept)


def write(path, text):
    mode = path.stat().st_mode & 0o7777
    fd, temporary = tempfile.mkstemp(dir=path.parent, prefix=f".{path.name}.")
    try:
        with os.fdopen(fd, "w") as handle:
            handle.write(text)
        os.chmod(temporary, mode)
        os.replace(temporary, path)
    except BaseException:
        os.unlink(temporary)
        raise


def main(argv):
    if len(argv) == 4 and argv[1] == "add":
        path, block = Path(argv[2]), Path(argv[3]).read_text()
    elif len(argv) == 3 and argv[1] == "remove":
        path, block = Path(argv[2]), None
    else:
        fail("usage: hypr-block.py add FILE BLOCK | hypr-block.py remove FILE")

    if not path.exists():
        if block is None:
            return
        fail(f"{path} does not exist; Hyprland's autostart is not set up")
    if path.is_symlink() or not path.is_file():
        fail(f"{path} is not a regular file; left as it is")

    original = path.read_text()
    text = without_ours(original)
    if block is not None:
        if text and not text.endswith("\n"):
            text += "\n"
        if text and not text.endswith("\n\n"):
            text += "\n"
        text += f"{START}\n{block.rstrip()}\n{END}\n"
    elif text.endswith("\n\n") and not original.endswith("\n\n"):
        text = text[:-1]
    if text != original:
        write(path, text)


main(sys.argv)
