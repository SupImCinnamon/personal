#!/usr/bin/env python3
"""Firefox native messaging host for the Quickshell email code watcher.

Firefox starts this process when the content script reports an email-code
prompt.  It forwards only the page hostname to Quickshell; it never sees the
email, the code, or the page contents.
"""

from __future__ import annotations

import json
import re
import shutil
import struct
import subprocess
import sys
from pathlib import Path


def read_message() -> dict | None:
    header = sys.stdin.buffer.read(4)
    if len(header) < 4:
        return None
    length = struct.unpack("=I", header)[0]
    if length <= 0 or length > 1024 * 1024:
        return None
    try:
        value = json.loads(sys.stdin.buffer.read(length).decode("utf-8"))
    except Exception:
        return None
    return value if isinstance(value, dict) else None


def write_message(value: dict) -> None:
    data = json.dumps(value, separators=(",", ":")).encode("utf-8")
    sys.stdout.buffer.write(struct.pack("=I", len(data)) + data)
    sys.stdout.buffer.flush()


def main() -> int:
    message = read_message()
    if message is None:
        return 0

    origin = str(message.get("origin") or "")
    origin = re.sub(r"[^A-Za-z0-9._:\-\[\]]", "", origin)[:120]
    command = (shutil.which("quickshell") or shutil.which("qs")
               or ("/usr/bin/quickshell" if Path("/usr/bin/quickshell").exists() else None))
    if not command:
        write_message({"ok": False, "error": "quickshell not found"})
        return 0

    try:
        proc = subprocess.run(
            [command, "ipc", "call", "island", "emailCodeArmFrom", origin],
            timeout=8,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        if proc.returncode != 0:
            write_message({"ok": False, "error": "quickshell ipc failed"})
        else:
            write_message({"ok": True})
    except Exception as exc:
        write_message({"ok": False, "error": type(exc).__name__})
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
