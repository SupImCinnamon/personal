#!/usr/bin/env python3
"""Presses Discord controls through accessibility, the way a screen reader does.

Run by the island bridge as a long-lived service (--serve): JSON lines in, JSON
lines out, so nothing starts up when a button is pressed.

    {"op": "drawing", "on": true}          keep Discord drawing (while a ring shows)
    {"id": 1, "op": "accept", "caller": ""}  the ring popup's Join Call (decline: Dismiss);
                                            status 3 when there's no popup (Do Not Disturb)
    {"id": 2, "op": "accept", "call_view": true}
                                            the open DM's call view Join Call (decline: Dismiss);
                                            the bridge opens the DM first, through RPC
    {"id": 3, "op": "steps", "names": [...]} press these in order (`re:` for a pattern)
    {"id": 4, "op": "video_rect", "window": "Lillia"}
                                            where the stream video sits in a pop-out window
                                            titled so: "rect" [x, y, w, h] in window pixels
  ->
    {"id": 1, "status": 0, "message": "..."}

Also usable by hand: discord_a11y_press.py --accept|--decline [caller] | <name>...

Discord then runs exactly what a click would. AT-SPI is kept on by the bridge
(and the session's toolkit-accessibility setting).

Discord only puts dialogs and popups (the ring popup, the share dialog) in its
accessibility tree as its window redraws, and niri stops drawing a hidden window.
So a niri window cast of Discord runs while a ring shows and during presses: niri
draws a window it casts even off-screen. It's niri's own screencast API, not the
portal, so the island doesn't show it as a share. Its frames go to a separate
gst-launch-1.0 that drops them; that process is killed, never shut down (GStreamer's
pipewiresrc takes ~30 s to stop).
"""

import json
import re
import subprocess
import sys
import time

import gi

gi.require_version("Atspi", "2.0")
from gi.repository import Atspi, Gio, GLib  # noqa: E402

ROLES = ("button", "push button", "toggle button", "radio button", "tree item")
STEP_TIMEOUT = 10.0   # seconds to wait for each control
APP_TIMEOUT = 10.0    # seconds for Discord to show up on the a11y bus
MAX_NODES = 8000
DISCORD_APP_ID = "com.discord.libdiscord"
MUTTER = "org.gnome.Mutter.ScreenCast"


def log(*args):
    print(*args, file=sys.stderr, flush=True)


# ---- keeping a hidden Discord drawing ------------------------------------------------

class Drawing:
    """A niri window cast of Discord while held (counted: a ring and a press can overlap)."""

    def __init__(self):
        self.holders = 0
        self.session = self.sink = None
        self.bus = None
        self.since = None  # when the current cast started

    def hold(self):
        self.holders += 1
        # Start it, or restart it if the sink died on its own (it leaves an idle cast behind).
        if self.holders == 1 or (self.sink and self.sink.poll() is not None):
            self._stop()
            try:
                self._start()
            except Exception as e:
                log(f"no background cast ({e}); pressing anyway")
                self._stop()

    def release(self):
        self.holders = max(0, self.holders - 1)
        if self.holders == 0:
            self._stop()

    def __enter__(self):
        self.hold()
        return self

    def __exit__(self, *exc):
        self.release()

    def _start(self):
        out = subprocess.run(["niri", "msg", "--json", "windows"], capture_output=True, timeout=3, check=True).stdout
        window = next((w["id"] for w in json.loads(out) if w.get("app_id") == DISCORD_APP_ID), None)
        if window is None:
            raise RuntimeError("Discord's window not found")
        self.bus = self.bus or Gio.bus_get_sync(Gio.BusType.SESSION, None)

        def call(path, iface, method, args, ret):
            return self.bus.call_sync(MUTTER, path, iface, method, args, GLib.VariantType(ret) if ret else None,
                                      Gio.DBusCallFlags.NONE, 5000, None)
        self.session = call("/org/gnome/Mutter/ScreenCast", MUTTER, "CreateSession",
                            GLib.Variant("(a{sv})", ({},)), "(o)").unpack()[0]
        stream = call(self.session, MUTTER + ".Session", "RecordWindow",
                      GLib.Variant("(a{sv})", ({"window-id": GLib.Variant("t", window),
                                                "cursor-mode": GLib.Variant("u", 0)},)), "(o)").unpack()[0]
        node = []
        sub = self.bus.signal_subscribe(MUTTER, MUTTER + ".Stream", "PipeWireStreamAdded", stream, None,
                                        Gio.DBusSignalFlags.NONE, lambda *a: node.append(a[5].unpack()[0]))
        call(self.session, MUTTER + ".Session", "Start", None, None)
        ctx, deadline = GLib.MainContext.default(), time.monotonic() + 5
        while not node and time.monotonic() < deadline:
            ctx.iteration(False)
            time.sleep(0.02)
        self.bus.signal_unsubscribe(sub)
        if not node:
            raise RuntimeError("no PipeWire node")
        self.sink = subprocess.Popen(["gst-launch-1.0", "-q", "pipewiresrc", f"path={node[0]}", "!", "fakesink", "sync=false"],
                                     stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.since = time.monotonic()

    def _stop(self):
        if self.session:
            try:
                self.bus.call_sync(MUTTER, self.session, MUTTER + ".Session", "Stop", None, None,
                                   Gio.DBusCallFlags.NONE, 5000, None)
            except Exception:
                pass
        if self.sink:
            self.sink.kill()
            self.sink.wait()
        self.session = self.sink = self.since = None


# ---- finding and pressing ------------------------------------------------------------

def discord_app():
    desk = Atspi.get_desktop(0)
    for i in range(desk.get_child_count()):
        app = desk.get_child_at_index(i)
        if app and re.search("discord", app.get_name() or "", re.I):
            return app
    return None


def matcher(name):
    if name.startswith("re:"):
        pattern = re.compile(name[3:])
        return lambda text: bool(pattern.search(text))
    return lambda text: text == name


def find(node, pred, dialogs=(), depth=0, seen=None):
    """First node where pred(role, name, enclosing dialog names) holds."""
    seen = seen if seen is not None else [0]
    if node is None or seen[0] > MAX_NODES or depth > 80:
        return None
    seen[0] += 1
    try:
        name, role = node.get_name() or "", node.get_role_name()
        if role in ROLES and pred(role, name, dialogs):
            return node
        if role == "dialog":
            dialogs = dialogs + (name,)
        for i in range(node.get_child_count()):
            hit = find(node.get_child_at_index(i), pred, dialogs, depth + 1, seen)
            if hit:
                return hit
    except Exception:
        pass  # nodes vanish while Discord redraws
    return None


def top_dialogs(app):
    """Dialogs right under Discord's windows: popups live there, so no full walk is needed."""
    out = []
    try:
        for i in range(app.get_child_count()):
            frame = app.get_child_at_index(i)
            for j in range(frame.get_child_count() if frame else 0):
                child = frame.get_child_at_index(j)
                if child and child.get_role_name() == "dialog":
                    out.append(child)
    except Exception:
        pass
    return out


def pressable(node):
    action = node.get_action_iface() if node else None
    return action if action and action.get_n_actions() > 0 and \
        node.get_state_set().contains(Atspi.StateType.ENABLED) else None


def press_first(app, finders, timeout=STEP_TIMEOUT):
    """Waits for the first pressable result among finders(app) and presses it: its index, or None."""
    deadline = time.monotonic() + timeout
    while True:
        for i, finder in enumerate(finders):
            node = finder(app)
            action = pressable(node)
            if action and action.do_action(0):
                return i
        if time.monotonic() >= deadline:
            return None
        time.sleep(0.1)


def by_name(name):
    matches = matcher(name)
    return lambda app: find(app, lambda role, text, dialogs: matches(text))


def popup_button(button, caller):
    """`button` in the ring popup, a dialog named "<caller> Incoming Call...", searched shallowly."""
    def finder(app):
        for dialog in top_dialogs(app):
            name = dialog.get_name() or ""
            if "Incoming Call" in name and (not caller or name.startswith(caller)):
                hit = find(dialog, lambda role, text, dialogs: text == button)
                if hit:
                    return hit
        return None
    return finder


def call_view_button(button):
    """`button` ("Join Call" or "Dismiss") in an open DM's ringing call view: they sit side
    by side, so look only beside Join Call (other Dismiss buttons exist elsewhere)."""
    def finder(app):
        join = find(app, lambda role, text, dialogs: text == "Join Call" and not dialogs)
        if join is None or button == "Join Call":
            return join
        row = join.get_parent()
        for i in range(row.get_child_count() if row else 0):
            child = row.get_child_at_index(i)
            if child and child.get_name() == button and child.get_role_name() in ROLES:
                return child
        return None
    return finder


# ---- operations ------------------------------------------------------------------------

def popup_timeout(drawing):
    """How long to wait for the ring popup. It reaches the tree ~1.5 s after Discord starts
    drawing; if the ring has been drawn that long without one, it's Do Not Disturb."""
    if drawing.since is None:
        return 2.0
    return max(0.1, 2.0 - (time.monotonic() - drawing.since))


def answer_popup(app, button, caller, drawing):
    """The ring popup's `button`; status 3 when there's no popup (Do Not Disturb): then the
    bridge opens the DM through RPC and asks for `call_view`."""
    if press_first(app, [popup_button(button, caller)], timeout=popup_timeout(drawing)) is None:
        return 3, "no ring popup"
    return 0, f"pressed the popup's {button!r}"


def answer_call_view(app, button):
    if press_first(app, [call_view_button(button)]) is None:
        return 1, f"could not press the call view's {button!r}"
    return 0, f"pressed the call view's {button!r}"


def video_rect(app, title):
    """The `video` node's box in the pop-out window titled `title` (shallow: it sits right
    under the frame)."""
    for i in range(app.get_child_count()):
        frame = app.get_child_at_index(i)
        if frame is None or frame.get_name() != title:
            continue
        for j in range(frame.get_child_count()):
            node = frame.get_child_at_index(j)
            if node is not None and node.get_role_name() == "video":
                e = node.get_extents(Atspi.CoordType.WINDOW)
                if e.width > 0 and e.height > 0:
                    return 0, "found", [e.x, e.y, e.width, e.height]
    return 1, "no video in that window", None


def steps(app, names):
    for name in names:
        if press_first(app, [by_name(name)]) is None:
            return 1, f"could not press {name!r}"
    return 0, "pressed " + ", ".join(map(repr, names))


def wait_for_app():
    deadline = time.monotonic() + APP_TIMEOUT
    app = discord_app()
    while app is None and time.monotonic() < deadline:
        time.sleep(0.25)
        app = discord_app()
    return app


def run(drawing, op, req):
    app = wait_for_app()
    if app is None:
        return 1, "Discord is not on the accessibility bus"
    if op == "video_rect":  # read-only, and the relay keeps the pop-out drawing
        return video_rect(app, req.get("window") or "")
    button = {"accept": "Join Call", "decline": "Dismiss"}.get(op)
    if op in ("accept", "decline") and req.get("call_view"):
        op = "call_view"
    with drawing:
        if op in ("accept", "decline"):
            return answer_popup(app, button, req.get("caller") or "", drawing)
        if op == "call_view":
            return answer_call_view(app, button)
        if op == "steps":
            return steps(app, req.get("names") or [])
    return 2, f"unknown op {op!r}"


def serve():
    drawing = Drawing()
    for line in sys.stdin:
        try:
            req = json.loads(line)
        except ValueError:
            continue
        op = req.get("op")
        if op == "drawing":
            (drawing.hold if req.get("on") else drawing.release)()
            continue
        extra = None
        try:
            status, message, *extra = run(drawing, op, req)
        except Exception as e:
            status, message = 1, f"{e.__class__.__name__}: {e}"
        reply = {"id": req.get("id"), "status": status, "message": message}
        if extra:
            reply["rect"] = extra[0]
        print(json.dumps(reply), flush=True)
    drawing.holders = 1
    drawing.release()


def main(args):
    if args == ["--serve"]:
        serve()
        return 0
    if args and args[0] in ("--accept", "--decline"):
        req = {"op": args[0][2:], "caller": args[1] if len(args) > 1 else ""}
    else:
        req = {"op": "steps", "names": args}
    status, message, *_ = run(Drawing(), req["op"], req)
    print(message, file=sys.stderr if status else sys.stdout)
    return status


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]) if len(sys.argv) > 1 else 2)
