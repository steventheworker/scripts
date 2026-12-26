#!/usr/bin/env python3
"""Prepend Alfred's query text to the newest quicknote Markdown file."""

from __future__ import annotations

import os
import sys
import tempfile
from pathlib import Path


def main() -> int:
    text = " ".join(sys.argv[1:])
    if not text.strip():
        print("Usage: quicknote-prepend.py <note text>", file=sys.stderr)
        return 2

    note_dir = Path(os.environ.get("QUICK_NOTE_DIR", Path.home() / "Documents" / ".vi"))
    notes = [path for path in note_dir.glob("*.md") if path.is_file()]
    if not notes:
        print(f"No quicknote Markdown files found in {note_dir}", file=sys.stderr)
        return 1

    target = max(notes, key=lambda path: path.stat().st_mtime_ns)
    original = target.read_bytes()
    addition = text.encode("utf-8")
    # Separate the new text from existing content, without adding a blank line.
    if not addition.endswith(b"\n"):
        addition += b"\n"
    fd, temp_name = tempfile.mkstemp(prefix=f".{target.name}.", dir=target.parent)
    try:
        with os.fdopen(fd, "wb") as temp:
            temp.write(addition)
            temp.write(original)
            temp.flush()
            os.fsync(temp.fileno())
        os.chmod(temp_name, target.stat().st_mode & 0o777)
        os.replace(temp_name, target)
    except BaseException:
        try:
            os.unlink(temp_name)
        except FileNotFoundError:
            pass
        raise

    print(f"Added to top of {target}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
