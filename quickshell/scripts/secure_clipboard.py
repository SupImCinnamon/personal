#!/usr/bin/env python3
"""Securely copy a one-time code to the Wayland clipboard.

The code is read from stdin so it never appears in argv or the environment.
After copying we remove the matching entry that cliphist just created, and
after a delay we clear the clipboard again if it still contains the code.
"""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
import time


def run(cmd: list[str], *, input_bytes: bytes | None = None,
        timeout: float = 5.0, quiet: bool = False) -> subprocess.CompletedProcess[bytes] | None:
    try:
        if quiet:
            # wl-copy forks a long-lived child that serves the selection.  If
            # that child inherits our stdout pipe, communicate() would wait for
            # it until the clipboard changes.  Send it to /dev/null instead.
            return subprocess.run(
                cmd, input=input_bytes, timeout=timeout,
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            )
        return subprocess.run(cmd, input=input_bytes, capture_output=True, timeout=timeout)
    except (FileNotFoundError, subprocess.TimeoutExpired, OSError):
        return None


def cliphist_entries() -> list[tuple[str, str]]:
    if not shutil.which("cliphist"):
        return []
    proc = run(["cliphist", "list"], timeout=5.0)
    if not proc or proc.returncode != 0:
        return []
    entries: list[tuple[str, str]] = []
    for line in proc.stdout.decode("utf-8", "replace").splitlines():
        ident, _, preview = line.partition("\t")
        if ident.strip():
            entries.append((ident.strip(), preview))
    return entries


def decode_clip(ident: str) -> bytes:
    proc = run(["cliphist", "decode", ident], timeout=5.0)
    return proc.stdout if proc and proc.returncode == 0 else b""


def purge_code_entries(code: str) -> bool:
    if not shutil.which("cliphist"):
        return False
    # The clipboard watcher is asynchronous, so poll briefly.  Check only the
    # newest entries by preview first; decoding images would be wasteful.
    deadline = time.monotonic() + 5.0
    wanted = code.encode("utf-8")
    while time.monotonic() < deadline:
        for ident, preview in cliphist_entries()[:30]:
            if preview.strip() != code:
                continue
            if decode_clip(ident).rstrip(b"\r\n") == wanted:
                run(["cliphist", "delete"], input_bytes=(ident + "\n").encode(), timeout=5.0)
                return True
        time.sleep(0.25)
    return False


def clipboard_text() -> str:
    proc = run(["wl-paste", "--no-newline"], timeout=3.0)
    if not proc or proc.returncode != 0:
        return ""
    return proc.stdout.decode("utf-8", "replace")


def main() -> int:
    parser = argparse.ArgumentParser(description="copy an OTP securely")
    parser.add_argument("--clear-after", type=int, default=60)
    args = parser.parse_args()

    code = sys.stdin.readline().strip()
    if not code or len(code) > 32:
        print(json.dumps({"ok": False, "error": "invalid code"}))
        return 1
    if not shutil.which("wl-copy"):
        print(json.dumps({"ok": False, "error": "wl-copy not found"}))
        return 1

    proc = run(["wl-copy"], input_bytes=code.encode("utf-8"), timeout=5.0, quiet=True)
    if not proc or proc.returncode != 0:
        print(json.dumps({"ok": False, "error": "could not write the clipboard"}))
        return 1

    # Remove matching entries from the top of clipboard history.  Exact-decoded
    # matches only, so unrelated clips are never touched.
    purged = purge_code_entries(code)
    print(json.dumps({"ok": True, "historyPurged": purged}), flush=True)

    if args.clear_after > 0:
        time.sleep(args.clear_after)
        if clipboard_text() == code:
            run(["wl-copy", "--clear"], timeout=5.0, quiet=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
