#!/usr/bin/env python3
"""Interactive setup for the Quickshell email code watcher.

The app password is stored in the Secret Service (gnome-keyring) and is never
written to the JSON config.  Run this once from a terminal:

    python3 ~/.config/quickshell/scripts/email_code_setup.py --provider gmail
"""

from __future__ import annotations

import argparse
import getpass
import imaplib
import json
import os
import shutil
import ssl
import subprocess
import sys
from pathlib import Path

CONFIG_PATH = Path.home() / ".config" / "quickshell" / "email-code.json"
SECRET_SERVICE = "quickshell-email-code"

PROVIDERS = {
    "gmail": {
        "host": "imap.gmail.com",
        "port": 993,
        "ssl": True,
        "starttls": False,
        "note": "Gmail requires 2-Step Verification, IMAP enabled (Gmail Settings > "
                "Forwarding and POP/IMAP), and a 16-character app password "
                "(Google Account > Security > App passwords).",
    },
    "outlook": {
        "host": "outlook.office365.com",
        "port": 993,
        "ssl": True,
        "starttls": False,
        "note": "Microsoft 365 often disables password-based IMAP. If the login test "
                "fails, use Gmail forwarding or an OAuth setup instead.",
    },
    "icloud": {
        "host": "imap.mail.me.com",
        "port": 993,
        "ssl": True,
        "starttls": False,
        "note": "iCloud requires an app-specific password.",
    },
    "fastmail": {
        "host": "imap.fastmail.com",
        "port": 993,
        "ssl": True,
        "starttls": False,
        "note": "Fastmail requires an app password.",
    },
    "proton": {
        "host": "127.0.0.1",
        "port": 1143,
        "ssl": False,
        "starttls": True,
        "note": "Start Proton Mail Bridge first. Its password is the bridge password, "
                "and the bridge's local certificate may need to be trusted.",
    },
    "custom": {
        "host": "",
        "port": 993,
        "ssl": True,
        "starttls": False,
        "note": "Enter your IMAP server details.",
    },
}


def prompt(text: str, default: str = "") -> str:
    suffix = f" [{default}]" if default else ""
    value = input(f"{text}{suffix}: ").strip()
    return value or default


def store_secret(email: str, password: str) -> None:
    if not shutil.which("secret-tool"):
        raise RuntimeError("secret-tool is not installed")
    # Clear old values first so the lookup cannot return a stale password.
    subprocess.run(
        ["secret-tool", "clear", "service", SECRET_SERVICE, "account", email],
        capture_output=True,
        text=True,
    )
    proc = subprocess.run(
        [
            "secret-tool", "store", "--label", "Quickshell email code",
            "service", SECRET_SERVICE, "account", email,
        ],
        input=password,
        capture_output=True,
        text=True,
        timeout=30,
    )
    if proc.returncode != 0:
        raise RuntimeError(proc.stderr.strip() or "could not store the password in the keyring")


def test_login(cfg: dict) -> None:
    context = ssl.create_default_context()
    if cfg["ssl"]:
        imap: imaplib.IMAP4 = imaplib.IMAP4_SSL(
            cfg["host"], int(cfg["port"]), ssl_context=context, timeout=30
        )
    else:
        imap = imaplib.IMAP4(cfg["host"], int(cfg["port"]), timeout=30)
        if cfg.get("starttls"):
            imap.starttls(ssl_context=context)
    try:
        imap.login(cfg["username"], cfg["password"])
        status, _ = imap.select(cfg["mailbox"], readonly=True)
        if status != "OK":
            raise RuntimeError(f"could not open mailbox {cfg['mailbox']}")
    finally:
        try:
            imap.logout()
        except Exception:
            pass


def write_config(cfg: dict) -> None:
    config = {key: value for key, value in cfg.items() if key != "password"}
    CONFIG_PATH.parent.mkdir(parents=True, exist_ok=True)
    tmp = CONFIG_PATH.with_suffix(".tmp")
    with tmp.open("w", encoding="utf-8") as f:
        json.dump(config, f, indent=2, ensure_ascii=False)
        f.write("\n")
    os.chmod(tmp, 0o600)
    os.replace(tmp, CONFIG_PATH)


def remove_setup() -> int:
    try:
        config = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
        email = config.get("email")
    except Exception:
        email = None
    if email:
        subprocess.run(
            ["secret-tool", "clear", "service", SECRET_SERVICE, "account", email],
            capture_output=True,
            text=True,
        )
    try:
        CONFIG_PATH.unlink()
    except FileNotFoundError:
        pass
    print("Removed the Quickshell email code configuration and stored password.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Set up the Quickshell email code watcher")
    parser.add_argument("--provider", choices=sorted(PROVIDERS), default="gmail")
    parser.add_argument("--email", help="email address / IMAP username")
    parser.add_argument("--host")
    parser.add_argument("--port", type=int)
    parser.add_argument("--mailbox", default="INBOX")
    parser.add_argument("--ssl", dest="ssl", action="store_true", default=None,
                        help="force IMAP over SSL")
    parser.add_argument("--no-ssl", dest="ssl", action="store_false",
                        help="disable implicit SSL (use with --starttls or a local bridge)")
    parser.add_argument("--starttls", action="store_true",
                        help="upgrade a plain connection with STARTTLS")
    parser.add_argument("--remove", action="store_true", help="remove the stored configuration")
    args = parser.parse_args()

    if args.remove:
        return remove_setup()

    preset = dict(PROVIDERS[args.provider])
    print(f"\nQuickshell email code watcher — {args.provider}")
    if preset["note"]:
        print(f"Note: {preset['note']}\n")

    email = args.email or prompt("Email address")
    if not email:
        print("An email address is required.", file=sys.stderr)
        return 1

    host = args.host or preset["host"]
    port = args.port or preset["port"]
    if not host:
        host = prompt("IMAP host")
        port = int(prompt("IMAP port", "993"))
    if not host:
        print("An IMAP host is required.", file=sys.stderr)
        return 1

    password = getpass.getpass("App password (input is hidden): ").replace(" ", "").strip()
    if not password:
        print("An app password is required.", file=sys.stderr)
        return 1

    cfg = {
        "provider": args.provider,
        "email": email,
        "username": email,
        "host": host,
        "port": int(port),
        "ssl": bool(preset["ssl"]) if args.ssl is None else bool(args.ssl),
        "starttls": bool(preset["starttls"]) or bool(args.starttls),
        "mailbox": args.mailbox,
        "password_service": SECRET_SERVICE,
        "password": password,
    }

    print("\nTesting the IMAP login…")
    try:
        test_login(cfg)
    except Exception as exc:
        print(f"Login failed: {exc}", file=sys.stderr)
        print("Nothing was saved. Check the app password and provider settings.", file=sys.stderr)
        return 1

    try:
        store_secret(email, password)
    except Exception as exc:
        print(f"Could not store the password: {exc}", file=sys.stderr)
        return 1

    write_config(cfg)
    print(f"\nSaved {CONFIG_PATH} (mode 0600).")
    print("The app password is in the system keyring, not in that file.")
    print("\nNext: load the Firefox extension in browser-extension/ and make sure the")
    print("native messaging host is installed at ~/.mozilla/native-messaging-hosts/.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
