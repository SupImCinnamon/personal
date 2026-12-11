#!/usr/bin/env python3
"""ytdl-cinnamon.py — YouTube downloader for niri + firefox + fuzzel + yt-dlp.

!!!!! MADE BY AI !!!!!

Flow: detect current Firefox/YouTube tab -> confirm -> format (mp3/mp4)
      -> quality (mp4 only) -> output name -> download to $HOME/Videos/YTDLP

Notes:
  - Firefox does not expose the tab URL to the compositor, so "detection"
    is two-part: window title (what video) + places.sqlite history
    (what URL). Falls back to ytsearch1: if no URL is found.
  - --no-playlist is intentional: prevents pasting a "watch?v=..&list=.."
    URL from nuking your disk with a 200-video playlist. Remove it if you
    ever want full playlists.
  - UI tools (fuzzel/dunstify/wl-paste/niri/yt-dlp) are called via
    subprocess; Python owns all logic, parsing, and sqlite access.
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import re
import shutil
import sqlite3
import subprocess
import sys
import tempfile

OUTPUTDIR = os.path.expanduser("~/Videos/YTDLP")
APP = "YT Downloader"

YT_RE = re.compile(
    r"https?://(www\.|m\.|music\.)?"
    r"(youtube\.com/(watch\?[^\s\"']+|shorts/[^\s\"']+|live/[^\s\"']+)"
    r"|youtu\.be/[^\s\"']+)"
)

FIREFOX_IDS = {"firefox", "org.mozilla.firefox", "firefox-esr"}

QUALITY_MAP = {
    "Best (recommended)": "bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/b",
    "1080p": "bv*[height<=1080][ext=mp4]+ba[ext=m4a]/bv*[height<=1080]+ba/b",
    "720p": "bv*[height<=720][ext=mp4]+ba[ext=m4a]/bv*[height<=720]+ba/b",
    "480p": "bv*[height<=480][ext=mp4]+ba[ext=m4a]/bv*[height<=480]+ba/b",
}


def notify(msg: str) -> None:
    if shutil.which("dunstify"):
        subprocess.run([dunstify_bin(), APP, msg])


def dunstify_bin() -> str:
    return shutil.which("dunstify") or "dunstify"


def fuzzel_menu(options: list[str], prompt: str, width: int, message: str = "") -> str | None:
    args = ["fuzzel", "-d", "-p", prompt, "-w", str(width), "-l", str(len(options))]
    if message:
        args += ["--mesg", message]
    p = subprocess.run(
        args,
        input="\n".join(options),
        capture_output=True,
        text=True,
    )
    if p.returncode != 0:
        return None
    lines = [ln.strip() for ln in p.stdout.splitlines() if ln.strip()]
    return lines[0] if lines else None


def fuzzel_input(prompt: str, placeholder: str = "", initial: str = "") -> str | None:
    args = ["fuzzel", "-d", "--prompt-only", prompt]
    if placeholder:
        args += ["--placeholder", placeholder]
    if initial:
        args += ["--search", initial]
    p = subprocess.run(args, capture_output=True, text=True)
    if p.returncode != 0:
        return None
    return p.stdout.strip()


def clipboard_url() -> str:
    if not shutil.which("wl-paste"):
        return ""
    p = subprocess.run(["wl-paste"], capture_output=True, text=True)
    m = YT_RE.search(p.stdout or "")
    return m.group(0) if m else ""


def is_youtube_url(s: str) -> bool:
    return YT_RE.search(s) is not None


def focused_youtube_title() -> str:
    try:
        p = subprocess.run(
            ["niri", "msg", "-j", "windows"], capture_output=True, text=True
        )
        wins = json.loads(p.stdout or "[]")
    except (json.JSONDecodeError, OSError):
        return ""
    ff = [
        w
        for w in wins
        if str(w.get("app_id", "")).lower() in FIREFOX_IDS
        and "YouTube" in str(w.get("title", ""))
    ]

    def ts(w: dict) -> tuple:
        t = w.get("focus_timestamp") or {}
        return (t.get("secs", 0), t.get("nanos", 0))

    ff.sort(key=ts, reverse=True)
    return str(ff[0].get("title", "")) if ff else ""


def clean_videoname(title: str) -> str:
    name = title
    for suffix in (" — Mozilla Firefox", " — Firefox", " - Mozilla Firefox"):
        if name.endswith(suffix):
            name = name[: -len(suffix)]
            break
    for suffix in (" - YouTube Music", " - YouTube"):
        if name.endswith(suffix):
            name = name[: -len(suffix)]
            break
    return name


def recent_youtube_url(hint: str = "") -> str:
    hint_words = {w.lower() for w in hint.split() if len(w) > 3}
    dbs = sorted(
        glob.glob(os.path.expanduser("~/.mozilla/firefox/*/places.sqlite")),
        key=os.path.getmtime,
        reverse=True,
    )
    for db in dbs:
        fd, tmp = tempfile.mkstemp(suffix=".sqlite")
        os.close(fd)
        try:
            shutil.copy2(db, tmp)
            con = sqlite3.connect(tmp)
            rows = con.execute(
                """SELECT url, title FROM moz_places
                   WHERE url LIKE '%youtube.com/watch%'
                      OR url LIKE '%youtu.be/%'
                      OR url LIKE '%youtube.com/shorts/%'
                      OR url LIKE '%youtube.com/live/%'
                   ORDER BY last_visit_date DESC LIMIT 15"""
            ).fetchall()
            con.close()
        except (OSError, sqlite3.Error):
            continue
        finally:
            try:
                os.unlink(tmp)
            except OSError:
                pass
        if not rows:
            continue
        if hint_words:
            best, best_score = "", 0
            for url, title in rows:
                t = str(title or "").lower()
                score = sum(1 for w in hint_words if w in t)
                if score > best_score:
                    best, best_score = url, score
            if best and best_score > 0:
                return best
        return rows[0][0]
    return ""


def sanitize_name(s: str) -> str:
    s = re.sub(r"[/\\]", "_", s)
    s = re.sub(r"[\x00-\x1f\x7f]", "", s).strip()
    return re.sub(r"\.(mp3|mp4|m4a|webm|mkv)$", "", s, flags=re.IGNORECASE)


def detect_video() -> tuple[str, str]:
    """Returns (videoname, history_url); either may be '' if not detected."""
    raw_title = focused_youtube_title()
    if not raw_title:
        return "", ""
    videoname = clean_videoname(raw_title)
    if not videoname:
        return "", ""
    return videoname, recent_youtube_url(videoname)


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="YouTube downloader (quickshell/fuzzel frontend + yt-dlp backend)")
    ap.add_argument("--detect-json", action="store_true", help="print detected video as JSON and exit")
    ap.add_argument("--url", help="skip detection, start from this URL (or ytsearch1: query)")
    ap.add_argument("--manual", action="store_true", help="skip detection, prompt for URL")
    ap.add_argument("--format", choices=("mp3", "mp4"), help="skip format prompt")
    ap.add_argument("--quality", help="mp4 quality label (Best (recommended), 1080p, 720p, 480p); skips quality prompt")
    ap.add_argument("--name", help="output name (empty = video title); skips name prompt")
    opts = ap.parse_args(argv)

    reqs = ("niri",) if opts.detect_json else ("yt-dlp", "fuzzel", "niri")
    for dep in reqs:
        if not shutil.which(dep):
            notify(f"Missing dependency: {dep}")
            print(f"Missing dependency: {dep}", file=sys.stderr)
            return 1
    try:
        os.makedirs(OUTPUTDIR, exist_ok=True)
    except OSError:
        notify(f"Cannot create {OUTPUTDIR}")
        return 1

    if opts.detect_json:
        videoname, hist_url = detect_video()
        print(json.dumps({"videoname": videoname, "url": hist_url}))
        return 0

    url = ""
    videoname = ""
    clip = clipboard_url()

    if opts.url:
        url = opts.url.strip()
    elif not opts.manual:
        videoname, hist_url = detect_video()

        if videoname:
            if hist_url:
                notify(f"Detected:\n{videoname}\n{hist_url}")
            else:
                notify(f"Detected (no URL in history, will search):\n{videoname}")
            short = videoname if len(videoname) <= 60 else videoname[:57] + "…"
            pick = fuzzel_menu(
                [f"Yes — download '{short}'", "No — enter URL manually"],
                "Auto found YouTube video — download it? ",
                width=60,
            )
            if pick is None:
                return 0 
            if pick.startswith("Yes"):
                url = hist_url if hist_url else f"ytsearch1:{videoname}"

    if not url:
        got = fuzzel_input("URL : ", "paste YouTube URL…", clip)
        if got is None:
            return 0
        url = got.strip()
        if not url:
            return 0
        if not is_youtube_url(url) and not url.startswith("ytsearch"):
            url = f"ytsearch1:{url}"

    if opts.format:
        fmt = opts.format
    else:
        fmt = fuzzel_menu(["mp3", "mp4"], "Format :", width=16)
        if not fmt:
            return 0

    quality_fmt = QUALITY_MAP["Best (recommended)"]
    if fmt == "mp4":
        if opts.quality:
            quality_fmt = QUALITY_MAP.get(opts.quality, QUALITY_MAP["Best (recommended)"])
        else:
            q = fuzzel_menu(list(QUALITY_MAP), "Quality ", width=22)
            if not q:
                return 0
            quality_fmt = QUALITY_MAP[q]

    if opts.name is not None:
        fname = opts.name.strip()
    else:
        got = fuzzel_input("Output name : ", "0 = video title")
        if got is None:
            return 0
        fname = got.strip()
    if not fname or fname == "0":
        out_tmpl, out_label = f"{OUTPUTDIR}/%(title)s.%(ext)s", "video title"
    else:
        fname = sanitize_name(fname)
        if not fname:
            out_tmpl, out_label = f"{OUTPUTDIR}/%(title)s.%(ext)s", "video title"
        else:
            out_tmpl, out_label = f"{OUTPUTDIR}/{fname}.%(ext)s", fname

    notify(f"Downloading ({fmt})…\n{out_label}")
    if fmt == "mp3":
        cmd = [
            "yt-dlp", "--no-playlist",
            "-x", "--audio-format", "mp3", "--audio-quality", "0",
            "-o", out_tmpl, url,
        ]
    else:
        cmd = [
            "yt-dlp", "--no-playlist",
            "-f", quality_fmt, "--remux-video", "mp4",
            "-o", out_tmpl, url,
        ]
    p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                       text=True)
    if p.returncode == 0:
        notify(f"Finished ✓\n{OUTPUTDIR}/")
    else:
        tail = "\n".join((p.stdout or "").splitlines()[-5:]) or "unknown error"
        notify(f"Download FAILED (code {p.returncode})\n{tail[:400]}")
    return p.returncode


if __name__ == "__main__":
    sys.exit(main())
