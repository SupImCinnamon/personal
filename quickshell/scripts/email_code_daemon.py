#!/usr/bin/env python3
"""Watch an IMAP inbox for one-time login codes and print JSON events.

The process is intentionally short-lived: Quickshell starts it when the
browser extension arms the watcher and stops it afterwards.  It only ever
reads the mailbox (EXAMINE + BODY.PEEK), never marks messages as seen, and
never writes the code or the email body to disk.

Protocol: one JSON object per line on stdout.  Commands are not read from
stdin; stopping is done by terminating the process.
"""

from __future__ import annotations

import argparse
import ctypes
import email
import email.policy
import html
import imaplib
import json
import os
import re
import signal
import ssl
import subprocess
import sys
import threading
import time
from datetime import datetime, timedelta, timezone
from email.header import decode_header, make_header
from email.utils import parseaddr, parsedate_to_datetime
from html.parser import HTMLParser
from pathlib import Path
from typing import Any

DEFAULT_CONFIG = Path.home() / ".config/quickshell" / "email-code.json"
DEFAULT_SERVICE = "quickshell-email-code"
# Gmail normally pushes IDLE notifications immediately, but their delivery can
# occasionally lag.  Re-entering IDLE every 15s also performs one cheap UID
# search, keeping the worst-case detection latency bounded without busy polling.
IDLE_SECONDS = 15
POLL_SECONDS = 20
MAX_HEADER_CANDIDATES = 40
MAX_BODY_MESSAGES = 12
MAX_BODY_BYTES = 131072
MAX_BODY_CHARS = 200000
SEEN_LIMIT = 60
IMAP_MONTHS = ("Jan", "Feb", "Mar", "Apr", "May", "Jun",
               "Jul", "Aug", "Sep", "Oct", "Nov", "Dec")


class ConfigError(Exception):
    pass


class KeyringError(Exception):
    pass


class AuthError(Exception):
    pass


class NoIdleError(Exception):
    pass


# ---------------------------------------------------------------------------
# process plumbing
# ---------------------------------------------------------------------------

def emit(event: dict[str, Any]) -> None:
    try:
        sys.stdout.write(json.dumps(event, ensure_ascii=False, separators=(",", ":")) + "\n")
        sys.stdout.flush()
    except (BrokenPipeError, OSError):
        raise SystemExit(0)


def set_parent_death_signal() -> None:
    """Make sure the watcher dies with Quickshell, even on a crash."""
    try:
        libc = ctypes.CDLL(None)
        libc.prctl(1, signal.SIGTERM, 0, 0, 0)  # PR_SET_PDEATHSIG
    except Exception:
        pass


def install_signal_handlers() -> None:
    def stop(_signum, _frame):
        # SystemExit unwinds the IMAP IDLE context manager, which sends DONE
        # and closes the connection cleanly.
        raise SystemExit(0)

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)


def watch_parent(parent_pid: int) -> None:
    """Exit if Quickshell reloaded and this process was orphaned.

    PR_SET_PDEATHSIG covers a crashed shell, but a QML reload can destroy the
    QProcess object while the shell keeps running.  In that case the child is
    reparented and would otherwise sit in IDLE until its watch window ends.
    """
    while True:
        time.sleep(5)
        if os.getppid() != parent_pid:
            os.kill(os.getpid(), signal.SIGTERM)
            return


# ---------------------------------------------------------------------------
# configuration / credentials
# ---------------------------------------------------------------------------

def load_config(path: Path) -> dict[str, Any]:
    if not path.exists():
        raise ConfigError("email-code.json not found; run the setup script")
    try:
        with path.open("r", encoding="utf-8") as f:
            cfg = json.load(f)
    except Exception as exc:
        raise ConfigError(f"could not read email-code.json: {type(exc).__name__}") from exc
    if not isinstance(cfg, dict):
        raise ConfigError("email-code.json is not an object")
    for key in ("email", "host"):
        if not cfg.get(key):
            raise ConfigError(f"email-code.json is missing {key}")
    cfg.setdefault("username", cfg["email"])
    cfg.setdefault("port", 993 if cfg.get("ssl", True) else 143)
    cfg.setdefault("ssl", True)
    cfg.setdefault("starttls", False)
    cfg.setdefault("mailbox", "INBOX")
    cfg.setdefault("password_service", DEFAULT_SERVICE)
    return cfg


def lookup_password(cfg: dict[str, Any]) -> str:
    account = str(cfg.get("email") or cfg.get("username"))
    service = str(cfg.get("password_service") or DEFAULT_SERVICE)
    try:
        proc = subprocess.run(
            ["secret-tool", "lookup", "service", service, "account", account],
            capture_output=True,
            text=True,
            timeout=20,
        )
    except FileNotFoundError as exc:
        raise KeyringError("secret-tool is not installed") from exc
    except subprocess.TimeoutExpired as exc:
        raise KeyringError("the keyring did not respond") from exc
    password = proc.stdout.rstrip("\r\n")
    if proc.returncode != 0 or not password:
        raise KeyringError("no app password found in the keyring")
    return password


# ---------------------------------------------------------------------------
# IMAP helpers
# ---------------------------------------------------------------------------

def imap_date(dt: datetime) -> str:
    # IMAP wants English month abbreviations regardless of the user's locale.
    return f"{dt.day:02d}-{IMAP_MONTHS[dt.month - 1]}-{dt.year:04d}"


def connect(cfg: dict[str, Any], password: str) -> imaplib.IMAP4:
    context = ssl.create_default_context(cafile=cfg.get("ca_file") or None)
    timeout = int(cfg.get("socket_timeout", IDLE_SECONDS + 90))
    try:
        if cfg.get("ssl", True):
            imap: imaplib.IMAP4 = imaplib.IMAP4_SSL(
                cfg["host"], int(cfg["port"]), ssl_context=context, timeout=timeout
            )
        else:
            imap = imaplib.IMAP4(cfg["host"], int(cfg["port"]), timeout=timeout)
            if cfg.get("starttls", False):
                imap.starttls(ssl_context=context)
    except (OSError, ssl.SSLError) as exc:
        raise ConnectionError(f"could not reach the mail server: {type(exc).__name__}") from exc

    try:
        imap.login(str(cfg.get("username") or cfg["email"]), password)
    except imaplib.IMAP4.error as exc:
        try:
            imap.logout()
        except Exception:
            pass
        raise AuthError("the mail server rejected the app password") from exc
    return imap


def examine(imap: imaplib.IMAP4, mailbox: str) -> None:
    # readonly=True sends EXAMINE, so no flags are changed.
    status, data = imap.select(mailbox, readonly=True)
    if status != "OK":
        raise imaplib.IMAP4.error(f"could not open {mailbox}")


def search_uids(imap: imaplib.IMAP4, *criteria: str) -> list[int]:
    status, data = imap.uid("SEARCH", None, *criteria)
    if status != "OK" or not data:
        return []
    return [int(part) for part in (data[0] or b"").split() if part.isdigit()]


def mailbox_max_uid(imap: imaplib.IMAP4) -> int:
    uids = search_uids(imap, "UID", "1:*")
    return max(uids) if uids else 0


def fetch_part(imap: imaplib.IMAP4, uid: int, spec: str) -> bytes:
    status, data = imap.uid("FETCH", str(uid), f"(UID {spec})")
    if status != "OK" or not data:
        return b""
    out = bytearray()
    for item in data:
        if isinstance(item, tuple) and len(item) >= 2 and isinstance(item[1], (bytes, bytearray)):
            out.extend(item[1])
    return bytes(out)


def fetch_headers(imap: imaplib.IMAP4, uid: int) -> bytes:
    return fetch_part(
        imap, uid,
        "BODY.PEEK[HEADER.FIELDS (FROM SUBJECT DATE MESSAGE-ID)]",
    )


def fetch_body(imap: imaplib.IMAP4, uid: int) -> bytes:
    return fetch_part(imap, uid, f"BODY.PEEK[]<0.{MAX_BODY_BYTES}>")


# ---------------------------------------------------------------------------
# email parsing
# ---------------------------------------------------------------------------

class _TextExtractor(HTMLParser):
    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.parts: list[str] = []
        self.skip = 0

    def handle_starttag(self, tag: str, attrs) -> None:
        if tag in ("script", "style", "head", "noscript"):
            self.skip += 1
        elif tag in ("br", "p", "div", "tr", "li", "h1", "h2", "h3", "h4"):
            self.parts.append("\n")

    def handle_endtag(self, tag: str) -> None:
        if tag in ("script", "style", "head", "noscript") and self.skip:
            self.skip -= 1
        elif tag in ("p", "div", "tr", "li", "h1", "h2", "h3", "h4"):
            self.parts.append("\n")

    def handle_data(self, data: str) -> None:
        if not self.skip:
            self.parts.append(data)


def html_to_text(markup: str) -> str:
    parser = _TextExtractor()
    try:
        parser.feed(markup)
        parser.close()
    except Exception:
        return html.unescape(re.sub(r"<[^>]+>", " ", markup))
    return html.unescape("".join(parser.parts))


def header_text(message: email.message.Message, name: str) -> str:
    value = message.get(name)
    if value is None:
        return ""
    try:
        return str(make_header(decode_header(str(value))))
    except Exception:
        return str(value)


def message_text(message: email.message.Message) -> str:
    pieces: list[str] = []
    for part in message.walk():
        if part.is_multipart():
            continue
        ctype = part.get_content_type()
        if ctype not in ("text/plain", "text/html"):
            continue
        if part.get_content_disposition() == "attachment":
            continue
        try:
            text = part.get_content()
        except Exception:
            payload = part.get_payload(decode=True) or b""
            charset = part.get_content_charset() or "utf-8"
            text = payload.decode(charset, "replace")
        if not isinstance(text, str):
            continue
        if ctype == "text/html":
            text = html_to_text(text)
        pieces.append(text)
        if sum(len(p) for p in pieces) > MAX_BODY_CHARS:
            break
    return "\n".join(pieces)[:MAX_BODY_CHARS]


# ---------------------------------------------------------------------------
# one-time-code extraction
# ---------------------------------------------------------------------------

KEYWORD_RE = re.compile(
    r"(?i)(?:verification|verify|security|authentication|auth|login|log[- ]?in|"
    r"sign[- ]?in|one[- ]?time|otp|passcode|code|token|"
    r"v[ée]rification|connexion|authentification|verificatie|aanmelden|"
    r"eenmalig|wachtwoord|mot\s+de\s+passe)"
)
CODE_CONTEXT_RE = re.compile(
    r"(?i)(?:code|otp|passcode|token|pin)\s*[:：\-]?\s*$"
)
BAD_CONTEXT_RE = re.compile(
    r"(?i)(?:order|invoice|tracking|total|price|amount|phone|tel|fax|"
    r"zip|postal|postcode|cvv|cvc|promo|coupon|discount|voucher|gift|"
    r"offer|sale|promotion|r[ée]duction|korting|actie|"
    r"commande|facture|prix|montant|tva|btw|bedrag|bestelling|"
    r"num[ée]ro\s+de\s+commande|https?://)"
)
EXPIRY_RE = re.compile(
    r"(?i)(?:expires?|valid)\s+(?:in|for)\s+(\d{1,2})\s*(?:min|minutes?|mins?)"
    r"|(?:expire|valable)\s+(?:dans|pendant)\s+(\d{1,2})\s*(?:min|minutes?)"
    r"|(?:vervalt|geldig)\s+(?:in|voor)\s+(\d{1,2})\s*(?:min|minuten)"
)
NUMERIC_RE = re.compile(r"(?<![\d])(\d{4,8})(?![\d])")
GROUPED_NUMERIC_RE = re.compile(r"(?<!\d)(\d{2,4}(?:[ \-]\d{2,4}){1,3})(?!\d)")
ALNUM_RE = re.compile(r"(?<![A-Z0-9])([A-Z0-9]{5,8})(?![A-Z0-9])")


def _candidate_score(text: str, start: int, end: int, subject: str, candidate: str) -> int:
    before = text[max(0, start - 120):start]
    after = text[end:min(len(text), end + 120)]
    context = before + " " + after
    score = 0

    if KEYWORD_RE.search(context):
        score += 5
    if CODE_CONTEXT_RE.search(before):
        score += 4
    if candidate in subject and KEYWORD_RE.search(subject):
        score += 3
    if BAD_CONTEXT_RE.search(before[-60:] + " " + after[:60]):
        score -= 8
    if len(candidate) == 6:
        score += 2
    elif len(candidate) == 8:
        score += 1
    elif len(candidate) == 4:
        score -= 1

    if len(candidate) == 4 and 1900 <= int(candidate) <= 2099:
        score -= 5
    if re.search(r"(?i)expires?|valid|expire|valable|vervalt|geldig", context):
        score += 1
    if re.search(r"(?i)(?:order|commande|bestelling|invoice|facture)", context):
        score -= 4
    return score


def extract_otp(subject: str, body: str) -> tuple[str, int, int]:
    """Return (code, ttl_minutes, score) or ("", 0, 0)."""
    subject = subject or ""
    body = body or ""
    text = subject + "\n" + body
    numeric: list[tuple[int, str, int, int]] = []

    for match in NUMERIC_RE.finditer(text):
        value = match.group(1)
        score = _candidate_score(text, match.start(1), match.end(1), subject, value)
        numeric.append((score, value, match.start(1), match.end(1)))

    for match in GROUPED_NUMERIC_RE.finditer(text):
        value = re.sub(r"[^0-9]", "", match.group(1))
        if not 4 <= len(value) <= 8:
            continue
        score = _candidate_score(text, match.start(), match.end(), subject, value) + 1
        numeric.append((score, value, match.start(), match.end()))

    best_code = ""
    best_score = 0
    if numeric:
        best_score, best_code, _, _ = max(numeric, key=lambda item: item[0])

    # Alphanumeric codes (Steam-style, or mixed codes) only when the context
    # is clearly about a verification code.  This keeps ordinary words out.
    if best_score < 9:
        for match in ALNUM_RE.finditer(text):
            value = match.group(1)
            if not (re.search(r"\d", value) and re.search(r"[A-Z]", value)):
                continue
            if value in {"HTTPS", "HTTP", "LOGIN", "EMAIL", "VERIFY", "TOKEN", "CODE", "OTP"}:
                continue
            before = text[max(0, match.start() - 100):match.start()]
            after = text[match.end():min(len(text), match.end() + 100)]
            context = before + " " + after
            if not KEYWORD_RE.search(context):
                continue
            score = _candidate_score(text, match.start(), match.end(), subject, value) + 3
            if score > best_score:
                best_score, best_code = score, value

    if best_score < 6 or not best_code:
        return "", 0, 0

    ttl = 10
    expiry = EXPIRY_RE.search(text)
    if expiry:
        raw = next((g for g in expiry.groups() if g), None)
        if raw:
            try:
                ttl = max(2, min(30, int(raw)))
            except ValueError:
                ttl = 10
    return best_code.upper(), ttl, best_score


def normalize_code(raw: Any) -> str:
    if not isinstance(raw, str):
        return ""
    value = re.sub(r"[\s\u200b-\u200d\ufeff]+", "", raw)
    value = re.sub(r"[^A-Za-z0-9-]", "", value).upper()
    if 4 <= len(value) <= 10:
        return value
    return ""


def redact_code(text: str, code: str) -> str:
    """Hide the extracted code inside metadata such as the subject line.

    Riot Games, for example, sends subjects like "Login Code: 649821".  The
    code card is masked, so the same code must not be visible in the subject.
    """
    chars = re.sub(r"[^A-Za-z0-9]", "", code or "")
    if not chars or not text:
        return text
    pattern = "[\\s\\-\\u2010-\\u2015]*".join(re.escape(char) for char in chars)
    return re.sub(pattern, "••••••", text, flags=re.IGNORECASE)


# ---------------------------------------------------------------------------
# events
# ---------------------------------------------------------------------------

class WatcherState:
    def __init__(self) -> None:
        self.seen: list[str] = []

    def remember(self, key: str) -> bool:
        """Return False if the message was already emitted."""
        if key in self.seen:
            return False
        self.seen.append(key)
        if len(self.seen) > SEEN_LIMIT:
            del self.seen[:len(self.seen) - SEEN_LIMIT]
        return True


def sender_text(message: email.message.Message) -> str:
    raw = header_text(message, "From")
    name, address = parseaddr(raw)
    if name and address:
        value = f"{name} <{address}>"
    else:
        value = address or name or raw
    value = re.sub(r"\s+", " ", value).strip()
    return value[:180]


def received_ms(message: email.message.Message) -> int:
    raw = header_text(message, "Date")
    try:
        dt = parsedate_to_datetime(raw)
        if dt is None:
            raise ValueError
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return int(dt.timestamp() * 1000)
    except Exception:
        return int(time.time() * 1000)


def event_is_fresh(event: dict[str, Any], lookback_minutes: int) -> bool:
    now = int(time.time() * 1000)
    return (event["expires"] > now
            and event["received"] >= now - lookback_minutes * 60 * 1000)


def build_event(raw: bytes, uid: int, cfg: dict[str, Any], state: WatcherState) -> dict[str, Any] | None:
    try:
        message = email.message_from_bytes(raw, policy=email.policy.default)
    except Exception:
        return None

    subject = re.sub(r"\s+", " ", header_text(message, "Subject")).strip()[:180]
    body = message_text(message)
    code, ttl, _score = extract_otp(subject, body)

    key = header_text(message, "Message-ID").strip() or f"uid:{uid}"
    if not code or not state.remember(key[:240]):
        return None

    received = received_ms(message)
    # If the Date header is wildly wrong, still show the code.
    now = int(time.time() * 1000)
    if received > now + 24 * 3600 * 1000:
        received = now
    expires = received + ttl * 60 * 1000
    return {
        "type": "code",
        "code": code,
        "sender": redact_code(sender_text(message), code),
        "received": received,
        "expires": expires,
        "detected": int(time.time() * 1000),
        "messageId": key[:240],
    }


def catch_up(imap: imaplib.IMAP4, cfg: dict[str, Any], state: WatcherState,
             last_uid: int, lookback_minutes: int) -> int:
    since = datetime.now(timezone.utc) - timedelta(minutes=lookback_minutes, days=1)
    recent = search_uids(imap, "SINCE", imap_date(since))[-MAX_HEADER_CANDIDATES:]
    if not recent:
        return last_uid

    newest = set(recent[-MAX_BODY_MESSAGES:])
    events: list[dict[str, Any]] = []
    for uid in recent:
        headers = fetch_headers(imap, uid)
        if not headers:
            continue
        hmsg = email.message_from_bytes(headers, policy=email.policy.default)
        subject = header_text(hmsg, "Subject")
        sender = header_text(hmsg, "From")
        likely = bool(KEYWORD_RE.search(subject + " " + sender))
        if uid not in newest and not likely:
            continue
        raw = fetch_body(imap, uid)
        if not raw:
            continue
        event = build_event(raw, uid, cfg, state)
        if event and event_is_fresh(event, lookback_minutes):
            events.append(event)

    # Oldest first so the newest code wins if the UI receives several.
    events.sort(key=lambda e: e["received"])
    for event in events:
        emit(event)
    return max(last_uid, max(recent))


def process_new(imap: imaplib.IMAP4, cfg: dict[str, Any], state: WatcherState,
                last_uid: int) -> int:
    uids = [uid for uid in search_uids(imap, "UID", f"{last_uid + 1}:*") if uid > last_uid]
    for uid in uids:
        raw = fetch_body(imap, uid)
        if not raw:
            continue
        event = build_event(raw, uid, cfg, state)
        if event and event_is_fresh(event, 30):
            emit(event)
    if uids:
        return max(uids)
    return last_uid


def poll_loop(imap: imaplib.IMAP4, cfg: dict[str, Any], state: WatcherState,
              last_uid: int, deadline: float) -> int:
    while time.monotonic() < deadline:
        time.sleep(min(POLL_SECONDS, max(0.0, deadline - time.monotonic())))
        try:
            imap.noop()
        except Exception:
            raise
        last_uid = process_new(imap, cfg, state, last_uid)
    return last_uid


def watch(imap: imaplib.IMAP4, cfg: dict[str, Any], state: WatcherState,
          last_uid: int, deadline: float) -> int:
    while time.monotonic() < deadline:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            break
        try:
            with imap.idle(duration=min(IDLE_SECONDS, remaining)) as idler:
                for typ, _data in idler:
                    # EXISTS is the useful one.  EXPUNGE/RECENT are harmless.
                    if typ == "EXISTS":
                        break
        except NoIdleError:
            return poll_loop(imap, cfg, state, last_uid, deadline)
        except imaplib.IMAP4.error as exc:
            message = str(exc).lower()
            if "idle" in message and ("not supported" in message or "unknown" in message):
                return poll_loop(imap, cfg, state, last_uid, deadline)
            raise
        last_uid = process_new(imap, cfg, state, last_uid)
    return last_uid


# ---------------------------------------------------------------------------
# main loop
# ---------------------------------------------------------------------------

def run(cfg: dict[str, Any], watch_minutes: int, lookback_minutes: int) -> int:
    emit({"type": "status", "state": "connecting", "account": cfg.get("email", "")})
    try:
        password = lookup_password(cfg)
    except (KeyringError, ConfigError) as exc:
        emit({"type": "error", "kind": "keyring", "message": str(exc)})
        return 3

    deadline = time.monotonic() + watch_minutes * 60
    backoff = 2
    last_uid = 0
    state = WatcherState()
    connected_once = False

    while time.monotonic() < deadline:
        imap = None
        try:
            imap = connect(cfg, password)
            examine(imap, str(cfg.get("mailbox") or "INBOX"))
            if not connected_once:
                last_uid = mailbox_max_uid(imap)
                last_uid = catch_up(imap, cfg, state, last_uid, lookback_minutes)
                connected_once = True
            else:
                # A reconnect may have missed messages that arrived while offline.
                last_uid = process_new(imap, cfg, state, last_uid)
            emit({
                "type": "status",
                "state": "watching",
                "account": cfg.get("email", ""),
                "mailbox": cfg.get("mailbox", "INBOX"),
            })
            backoff = 2
            last_uid = watch(imap, cfg, state, last_uid, deadline)
        except AuthError as exc:
            emit({"type": "error", "kind": "auth", "message": str(exc)})
            return 2
        except (ConfigError, KeyringError) as exc:
            emit({"type": "error", "kind": "config", "message": str(exc)})
            return 3
        except (ConnectionError, TimeoutError, OSError, ssl.SSLError,
                imaplib.IMAP4.abort, EOFError) as exc:
            if time.monotonic() >= deadline:
                break
            emit({
                "type": "status",
                "state": "reconnecting",
                "message": "mail server unreachable; retrying",
            })
            time.sleep(min(backoff, max(0.0, deadline - time.monotonic())))
            backoff = min(backoff * 2, 60)
        except imaplib.IMAP4.error as exc:
            if time.monotonic() >= deadline:
                break
            text = str(exc)
            if "authentication" in text.lower() or "login" in text.lower():
                emit({"type": "error", "kind": "auth", "message": "the mail server rejected the app password"})
                return 2
            emit({"type": "status", "state": "reconnecting", "message": "mail server error; retrying"})
            time.sleep(min(backoff, max(0.0, deadline - time.monotonic())))
            backoff = min(backoff * 2, 60)
        except SystemExit:
            raise
        except Exception as exc:
            # Never include message content or credentials in the diagnostic.
            emit({
                "type": "status",
                "state": "reconnecting",
                "message": f"unexpected watcher error ({type(exc).__name__}); retrying",
            })
            time.sleep(min(backoff, max(0.0, deadline - time.monotonic())))
            backoff = min(backoff * 2, 60)
        finally:
            if imap is not None:
                try:
                    imap.logout()
                except Exception:
                    pass

    emit({"type": "status", "state": "stopped"})
    return 0


def demo() -> int:
    emit({"type": "status", "state": "connecting", "account": "demo@example.com"})
    time.sleep(1.0)
    emit({"type": "status", "state": "watching", "account": "demo@example.com", "mailbox": "INBOX"})
    time.sleep(1.5)
    now = int(time.time() * 1000)
    emit({
        "type": "code",
        "code": "123456",
        "sender": "Demo Service <no-reply@example.com>",
        "received": now,
        "expires": now + 10 * 60 * 1000,
        "messageId": "demo@example.com",
    })
    # Keep the process alive so the UI can exercise Stop / expiry.
    try:
        time.sleep(60)
    except SystemExit:
        pass
    return 0


def test_eml(path: Path) -> int:
    raw = path.read_bytes()
    message = email.message_from_bytes(raw, policy=email.policy.default)
    subject = header_text(message, "Subject")
    body = message_text(message)
    code, ttl, score = extract_otp(subject, body)
    print(json.dumps({
        "subject": subject,
        "sender": sender_text(message),
        "code": code,
        "ttl": ttl,
        "score": score,
    }, ensure_ascii=False))
    return 0 if code else 1


def main() -> int:
    parser = argparse.ArgumentParser(description="Quickshell email code watcher")
    parser.add_argument("--config", type=Path, default=DEFAULT_CONFIG)
    parser.add_argument("--watch-minutes", type=int, default=10)
    parser.add_argument("--lookback-minutes", type=int, default=10)
    parser.add_argument("--demo", action="store_true", help="emit a synthetic code for UI testing")
    parser.add_argument("--test-eml", type=Path, help="parse a local .eml file and print the result")
    args = parser.parse_args()

    set_parent_death_signal()
    install_signal_handlers()
    threading.Thread(target=watch_parent, args=(os.getppid(),), daemon=True).start()

    if args.test_eml:
        return test_eml(args.test_eml)
    if args.demo:
        return demo()

    try:
        cfg = load_config(args.config)
    except ConfigError as exc:
        emit({"type": "error", "kind": "config", "message": str(exc)})
        return 3

    return run(cfg, max(1, args.watch_minutes), max(1, args.lookback_minutes))


if __name__ == "__main__":
    raise SystemExit(main())
