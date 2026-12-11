#!/usr/bin/env python3
"""Island password vault sidecar.

Wraps keepassxc-cli (the CLI only; the KeePassXC app never needs to run) around
a .kdbx file.  The master password lives in this process's memory only and is
fed to keepassxc-cli through stdin, never argv or the environment.

Protocol: one JSON object per line on stdin, one JSON event per line on stdout.
Secrets are only ever written to stdout for an explicit {"cmd": "reveal"}.

  -> {"cmd": "unlock", "password": "..."}
  -> {"cmd": "lock"}
  -> {"cmd": "type", "path": "Group/Entry", "mode": "login|password|username|totp", "enter": true}
  -> {"cmd": "copy", "path": "...", "field": "password|username|totp"}
  -> {"cmd": "reveal", "path": "..."}
  -> {"cmd": "context"}
  -> {"cmd": "touch"}                      (resets the idle auto-lock timer)

Typing goes through a virtual keyboard on /dev/uinput, so it works in every
Wayland client (Electron, Qt, GTK, Wine, games).  Characters are resolved with
libxkbcommon against the real keyboard layout, so AZERTY etc. type correctly.
"""

from __future__ import annotations

import argparse
import csv
import ctypes
import io
import json
import os
import select
import shutil
import subprocess
import sys
import threading
import time

# ---------------------------------------------------------------------------
# output

_out_lock = threading.Lock()


def emit(**event) -> None:
    with _out_lock:
        sys.stdout.write(json.dumps(event, ensure_ascii=False) + "\n")
        sys.stdout.flush()


# ---------------------------------------------------------------------------
# keepassxc-cli

class VaultError(Exception):
    pass


class Vault:
    def __init__(self, db: str, keyfile: str = ""):
        self.db = db
        self.keyfile = keyfile
        self.password: str | None = None
        self.entries: list[dict] = []

    @property
    def unlocked(self) -> bool:
        return self.password is not None

    def _cli(self, args: list[str], password: str | None = None, timeout: float = 20.0) -> str:
        pw = self.password if password is None else password
        cmd = ["keepassxc-cli", args[0]]
        if self.keyfile:
            cmd += ["-k", self.keyfile]
        cmd += args[1:]
        try:
            proc = subprocess.run(cmd, input=((pw or "") + "\n").encode(),
                                  capture_output=True, timeout=timeout)
        except FileNotFoundError:
            raise VaultError("keepassxc-cli not found")
        except subprocess.TimeoutExpired:
            raise VaultError("keepassxc-cli timed out")
        if proc.returncode != 0:
            lines = [l for l in proc.stderr.decode("utf-8", "replace").splitlines()
                     if l.strip() and not l.startswith("Enter password")]
            if any("Invalid credentials" in l for l in lines):
                raise VaultError("Wrong master password")
            raise VaultError(lines[0][:160] if lines else "keepassxc-cli failed")
        return proc.stdout.decode("utf-8", "replace")

    def unlock(self, password: str) -> None:
        if not os.path.exists(self.db):
            raise VaultError("Vault file not found")
        paths = [p for p in self._cli(["ls", "-R", "-f", self.db], password).splitlines()
                 if p and not p.endswith("/")]
        # CSV carries metadata for every entry in one call.  Passwords in it are
        # discarded right away; they are fetched on demand with `show`.
        rows = csv.DictReader(io.StringIO(self._cli(["export", "-f", "csv", self.db], password)))
        meta: dict[str, dict] = {}
        for row in rows:
            group = row.get("Group", "")
            group = group.split("/", 1)[1] if "/" in group else ""
            title = row.get("Title", "")
            path = f"{group}/{title}" if group else title
            meta[path] = {
                "path": path, "title": title, "group": group,
                "username": row.get("Username", ""), "url": row.get("URL", ""),
                "totp": bool(row.get("TOTP")),
            }
        self.password = password
        self.entries = sorted(
            (meta.get(p) or {"path": p, "title": p.rsplit("/", 1)[-1], "group": "",
                             "username": "", "url": "", "totp": False} for p in paths),
            key=lambda e: e["title"].lower())

    def lock(self) -> None:
        self.password = None
        self.entries = []

    def field(self, path: str, attr: str) -> str:
        if not self.unlocked:
            raise VaultError("Vault is locked")
        if attr == "totp":
            return self._cli(["show", "-t", self.db, path]).strip()
        name = {"password": "Password", "username": "UserName"}[attr]
        return self._cli(["show", "-s", "-a", name, self.db, path]).rstrip("\n")


# ---------------------------------------------------------------------------
# keyboard layout -> keycodes (libxkbcommon via ctypes)

KEY_TAB, KEY_ENTER, KEY_SPACE = 15, 28, 57


class XkbMap:
    """Maps a character to (evdev keycode, [modifier evdev keycodes])."""

    DEAD = {"^": 0xfe52, "~": 0xfe53, "`": 0xfe50, '"': 0xfe57, "'": 0xfe51}

    def __init__(self, layout: str, variant: str, options: str, model: str = ""):
        lib = ctypes.CDLL("libxkbcommon.so.0")
        self.lib = lib

        class Names(ctypes.Structure):
            _fields_ = [(n, ctypes.c_char_p) for n in
                        ("rules", "model", "layout", "variant", "options")]

        lib.xkb_context_new.restype = ctypes.c_void_p
        lib.xkb_keymap_new_from_names.restype = ctypes.c_void_p
        lib.xkb_keymap_new_from_names.argtypes = [ctypes.c_void_p, ctypes.POINTER(Names), ctypes.c_int]
        lib.xkb_keymap_min_keycode.argtypes = [ctypes.c_void_p]
        lib.xkb_keymap_max_keycode.argtypes = [ctypes.c_void_p]
        lib.xkb_keymap_num_levels_for_key.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint32]
        lib.xkb_keymap_key_get_syms_by_level.argtypes = [
            ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_uint32,
            ctypes.POINTER(ctypes.POINTER(ctypes.c_uint32))]
        lib.xkb_keymap_key_get_mods_for_level.argtypes = [
            ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_uint32,
            ctypes.POINTER(ctypes.c_uint32), ctypes.c_size_t]
        lib.xkb_keymap_mod_get_index.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
        lib.xkb_utf32_to_keysym.argtypes = [ctypes.c_uint32]
        lib.xkb_utf32_to_keysym.restype = ctypes.c_uint32

        ctx = lib.xkb_context_new(0)
        names = Names(b"", model.encode(), layout.encode(), variant.encode(), options.encode())
        self.keymap = lib.xkb_keymap_new_from_names(ctx, ctypes.byref(names), 0)
        if not self.keymap:
            raise VaultError(f"cannot compile keymap for layout '{layout}'")

        self.mod_bits = {}
        for name in ("Shift", "Lock", "Control", "Mod1", "Mod5"):
            idx = lib.xkb_keymap_mod_get_index(self.keymap, name.encode())
            if idx != 0xffffffff:
                self.mod_bits[name] = 1 << idx

        # keysym -> best (key, mask); and keysym of each key's level 0 (for modifiers).
        self.table: dict[int, tuple[int, int]] = {}
        self.base_sym: dict[int, int] = {}
        lo, hi = lib.xkb_keymap_min_keycode(self.keymap), min(lib.xkb_keymap_max_keycode(self.keymap), 255)  # evdev <= 247
        allowed = self.mod_bits.get("Shift", 0) | self.mod_bits.get("Mod5", 0)
        for key in range(lo, hi + 1):
            levels = lib.xkb_keymap_num_levels_for_key(self.keymap, key, 0)
            for level in range(levels):
                syms = ctypes.POINTER(ctypes.c_uint32)()
                n = lib.xkb_keymap_key_get_syms_by_level(self.keymap, key, 0, level, ctypes.byref(syms))
                if n != 1:
                    continue
                masks = (ctypes.c_uint32 * 4)()
                nm = lib.xkb_keymap_key_get_mods_for_level(self.keymap, key, 0, level, masks, 4)
                usable = [masks[i] for i in range(nm) if masks[i] & ~allowed == 0]
                if not usable:
                    continue
                mask = min(usable, key=lambda m: bin(m).count("1"))
                sym = syms[0]
                if level == 0:
                    self.base_sym[sym] = key
                # Prefer fewer modifiers when several keys produce the same symbol.
                if sym not in self.table or bin(mask).count("1") < bin(self.table[sym][1]).count("1"):
                    self.table[sym] = (key, mask)

        shift = self.base_sym.get(0xffe1)       # Shift_L
        lvl3 = self.base_sym.get(0xfe03)        # ISO_Level3_Shift
        self.mod_keys = {}
        if shift:
            self.mod_keys[self.mod_bits.get("Shift", 0)] = shift - 8
        if lvl3 and "Mod5" in self.mod_bits:
            self.mod_keys[self.mod_bits["Mod5"]] = lvl3 - 8

    def _lookup(self, sym: int):
        hit = self.table.get(sym)
        if not hit:
            return None
        key, mask = hit
        mods = []
        for bit, code in self.mod_keys.items():
            if mask & bit:
                mods.append(code)
                mask &= ~bit
        if mask:
            return None
        return key - 8, mods

    def strokes(self, ch: str) -> list[tuple[int, list[int]]]:
        if ch == "\t":
            return [(KEY_TAB, [])]
        if ch in "\r\n":
            return [(KEY_ENTER, [])]
        sym = self.lib.xkb_utf32_to_keysym(ord(ch))
        hit = self._lookup(sym)
        if hit:
            return [hit]
        dead = self.DEAD.get(ch)          # dead key followed by space yields the bare char
        if dead:
            hit = self._lookup(dead)
            if hit:
                return [hit, (KEY_SPACE, [])]
        raise VaultError(f"Cannot type {ch!r} on this keyboard layout")


class Typist:
    def __init__(self, xkb: XkbMap, delay_ms: float):
        self.xkb = xkb
        self.delay = delay_ms / 1000.0
        self.ui = None

    def ensure(self) -> None:
        if self.ui:
            return
        try:
            import evdev
            from evdev import UInput, ecodes
        except ImportError:
            raise VaultError("python-evdev is not installed")
        keys = [k for k in range(1, 249)]
        try:
            self.ui = UInput({ecodes.EV_KEY: keys}, name="island-vault-keyboard")
        except (PermissionError, OSError) as e:
            raise VaultError(f"cannot open /dev/uinput ({e.strerror or e})")
        time.sleep(0.4)   # let the compositor notice the new device

    def type_text(self, text: str, start_delay: float = 0.0) -> None:
        from evdev import ecodes
        plan = []
        for ch in text:
            plan.extend(self.xkb.strokes(ch))      # raises before anything is typed
        self.ensure()
        if start_delay:
            time.sleep(start_delay)
        ui = self.ui
        for code, mods in plan:
            for m in mods:
                ui.write(ecodes.EV_KEY, m, 1)
            ui.syn()
            ui.write(ecodes.EV_KEY, code, 1)
            ui.syn()
            time.sleep(self.delay)
            ui.write(ecodes.EV_KEY, code, 0)
            for m in reversed(mods):
                ui.write(ecodes.EV_KEY, m, 0)
            ui.syn()
            time.sleep(self.delay)

    def close(self) -> None:
        if self.ui:
            self.ui.close()
            self.ui = None


# ---------------------------------------------------------------------------
# helpers

def focused_window() -> dict:
    try:
        proc = subprocess.run(["niri", "msg", "--json", "focused-window"],
                              capture_output=True, timeout=2)
        data = json.loads(proc.stdout or b"null")
    except Exception:
        data = None
    if not isinstance(data, dict):
        return {}
    return {"appId": str(data.get("app_id") or ""), "title": str(data.get("title") or "")}


def clipboard_text() -> str:
    try:
        proc = subprocess.run(["wl-paste", "--no-newline"], capture_output=True, timeout=3)
        return proc.stdout.decode("utf-8", "replace") if proc.returncode == 0 else ""
    except Exception:
        return ""


def copy_secret(secret: str, clear_after: int) -> None:
    # --sensitive tells clipboard managers (cliphist) not to record it.
    subprocess.run(["wl-copy", "--sensitive"], input=secret.encode(), timeout=5,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def clear():
        time.sleep(clear_after)
        if clipboard_text() == secret:
            subprocess.run(["wl-copy", "--clear"], timeout=5,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    if clear_after > 0:
        threading.Thread(target=clear, daemon=True).start()


# ---------------------------------------------------------------------------

def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", required=True)
    ap.add_argument("--keyfile", default="")
    ap.add_argument("--layout", default="be")
    ap.add_argument("--variant", default="")
    ap.add_argument("--xkb-options", default="lv3:switch")
    ap.add_argument("--lock-minutes", type=float, default=5)
    ap.add_argument("--clipboard-seconds", type=int, default=30)
    ap.add_argument("--key-delay-ms", type=float, default=6)
    ap.add_argument("--focus-delay-ms", type=float, default=350)
    args = ap.parse_args()

    vault = Vault(args.db, args.keyfile)
    typist = None
    last_activity = time.monotonic()

    def get_typist() -> Typist:
        nonlocal typist
        if typist is None:
            typist = Typist(XkbMap(args.layout, args.variant, args.xkb_options), args.key_delay_ms)
        return typist

    def locked_event(reason: str = "") -> None:
        emit(event="state", locked=True, reason=reason, entries=[])

    emit(event="ready", exists=os.path.exists(args.db))
    locked_event()

    stdin = sys.stdin
    while True:
        ready, _, _ = select.select([stdin], [], [], 1.0)
        if vault.unlocked and args.lock_minutes > 0 \
                and time.monotonic() - last_activity > args.lock_minutes * 60:
            vault.lock()
            if typist:
                typist.close()
            locked_event("idle")
        if not ready:
            continue
        line = stdin.readline()
        if not line:
            break
        try:
            msg = json.loads(line)
            cmd = msg.get("cmd")
        except (ValueError, AttributeError):
            continue
        last_activity = time.monotonic()
        try:
            if cmd == "unlock":
                vault.unlock(str(msg.get("password", "")))
                emit(event="state", locked=False, entries=vault.entries)
                try:
                    get_typist().ensure()      # warm up the virtual keyboard now
                except VaultError as e:
                    emit(event="warning", message=str(e))
            elif cmd == "lock":
                vault.lock()
                if typist:
                    typist.close()
                locked_event("manual")
            elif cmd == "context":
                emit(event="context", **focused_window())
            elif cmd == "touch":
                pass
            elif cmd == "reveal":
                emit(event="revealed", path=msg["path"], password=vault.field(msg["path"], "password"))
            elif cmd == "copy":
                field = msg.get("field", "password")
                copy_secret(vault.field(msg["path"], field), args.clipboard_seconds)
                emit(event="done", action="copy", field=field, clearAfter=args.clipboard_seconds)
            elif cmd == "type":
                mode, path = msg.get("mode", "login"), msg["path"]
                t = get_typist()
                parts = []
                if mode == "login":
                    parts = [vault.field(path, "username"), "\t", vault.field(path, "password")]
                elif mode in ("password", "username"):
                    parts = [vault.field(path, mode)]
                elif mode == "totp":
                    parts = [vault.field(path, "totp")]
                if msg.get("enter"):
                    parts.append("\n")
                t.type_text("".join(parts), start_delay=args.focus_delay_ms / 1000.0)
                parts = None
                emit(event="done", action="type", mode=mode)
        except VaultError as e:
            emit(event="error", cmd=cmd, message=str(e))
        except (KeyError, OSError) as e:
            emit(event="error", cmd=cmd, message=f"{type(e).__name__}: {e}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
