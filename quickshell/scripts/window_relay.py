#!/usr/bin/env python3
"""Relays one window, through a niri window cast, as JPEG frames over loopback HTTP.

    RELAY_TOKEN=<secret> window_relay.py <niri window id> [fps]

Prints {"port": N} on stdout once serving. Then:

    GET http://127.0.0.1:N/<token>/frame?c=<viewer>  -> the newest JPEG this viewer hasn't
                                                     had (waits up to 2 s for one)

so a QML Image can show it (two Images taking turns, see DiscordStreamExpanded.qml):
no video player, no FFmpeg. Run by discord_island_bridge.py while the island shows a
popped-out Discord stream. Exits when stdin closes (the bridge went away) or on SIGTERM.

The JPEG encoder is a separate gst-launch-1.0, killed on exit (GStreamer's pipewiresrc
takes ~30 s to stop cleanly). niri casts a hidden window, but only at the rate it lets
the window redraw (≈10 fps when hidden), so motion is choppy until niri changes that.
"""

import hmac
import json
import os
import signal
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

from gi.repository import Gio, GLib

MUTTER = "org.gnome.Mutter.ScreenCast"
QUALITY = 92


def start_cast(bus, window):
    """A niri window cast of `window`: (session path, PipeWire node id)."""
    def call(path, iface, method, args, ret):
        return bus.call_sync(MUTTER, path, iface, method, args, GLib.VariantType(ret) if ret else None,
                             Gio.DBusCallFlags.NONE, 5000, None)
    session = call("/org/gnome/Mutter/ScreenCast", MUTTER, "CreateSession",
                   GLib.Variant("(a{sv})", ({},)), "(o)").unpack()[0]
    stream = call(session, MUTTER + ".Session", "RecordWindow",
                  GLib.Variant("(a{sv})", ({"window-id": GLib.Variant("t", window),
                                            "cursor-mode": GLib.Variant("u", 0)},)), "(o)").unpack()[0]
    node = []
    sub = bus.signal_subscribe(MUTTER, MUTTER + ".Stream", "PipeWireStreamAdded", stream, None,
                               Gio.DBusSignalFlags.NONE, lambda *a: node.append(a[5].unpack()[0]))
    call(session, MUTTER + ".Session", "Start", None, None)
    ctx, deadline = GLib.MainContext.default(), time.monotonic() + 5
    while not node and time.monotonic() < deadline:
        ctx.iteration(False)
        time.sleep(0.02)
    bus.signal_unsubscribe(sub)
    if not node:
        raise RuntimeError("no PipeWire node")
    return session, node[0]


class Frames:
    """The newest JPEG, and which one each viewer last had."""

    def __init__(self):
        self.cond = threading.Condition()
        self.number, self.jpeg = 0, b""
        self.served = {}

    def put(self, jpeg):
        with self.cond:
            self.number += 1
            self.jpeg = jpeg
            self.cond.notify_all()

    def next_for(self, viewer):
        with self.cond:
            self.cond.wait_for(lambda: self.number > self.served.get(viewer, 0), timeout=2)
            if len(self.served) > 16:  # viewers come and go with the island's views
                self.served.clear()
            self.served[viewer] = self.number
            return self.jpeg


def read_frames(stream, frames):
    """Splits gst's multipart output into JPEGs."""
    while True:
        length = None
        while True:
            line = stream.readline()
            if not line:
                return
            if line.lower().startswith(b"content-length:"):
                length = int(line.split(b":")[1])
            elif line in (b"\r\n", b"\n") and length is not None:
                break
        frames.put(stream.read(length))


def main():
    window = int(sys.argv[1])
    fps = int(sys.argv[2]) if len(sys.argv) > 2 else 30
    token = os.environ.pop("RELAY_TOKEN", "")
    if len(token) < 16:
        sys.exit("RELAY_TOKEN missing")

    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    session, node = start_cast(bus, window)
    pipeline = ["pipewiresrc", f"path={node}", "always-copy=true", "!", "videoconvert", "!", "videorate",
                "!", f"video/x-raw,format=I420,framerate={fps}/1", "!", "jpegenc", f"quality={QUALITY}",
                "!", "multipartmux", "boundary=frame", "!", "fdsink", "fd=1"]
    encoder = subprocess.Popen(["gst-launch-1.0", "-q", *pipeline], stdin=subprocess.DEVNULL,
                               stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)

    def stop(*_):
        try:
            bus.call_sync(MUTTER, session, MUTTER + ".Session", "Stop", None, None,
                          Gio.DBusCallFlags.NONE, 5000, None)
        except Exception:
            pass
        encoder.kill()
        os._exit(0)

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)

    frames = Frames()
    path = f"/{token}/frame"

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            url = urlparse(self.path)
            if not hmac.compare_digest(url.path.encode(), path.encode()):
                self.send_error(404)
                return
            jpeg = frames.next_for(parse_qs(url.query).get("c", [""])[0][:64])
            self.send_response(200)
            self.send_header("Content-Type", "image/jpeg")
            self.send_header("Content-Length", str(len(jpeg)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(jpeg)

        def log_message(self, *args):
            pass

    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    server.daemon_threads = True
    threading.Thread(target=read_frames, args=(encoder.stdout, frames), daemon=True).start()
    threading.Thread(target=server.serve_forever, daemon=True).start()
    # Stop when the bridge goes away (stdin closes) or the encoder dies.
    threading.Thread(target=lambda: (sys.stdin.read(), stop()), daemon=True).start()
    print(json.dumps({"port": server.server_address[1]}), flush=True)
    encoder.wait()
    stop()


if __name__ == "__main__":
    main()
