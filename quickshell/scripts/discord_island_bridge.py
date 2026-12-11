#!/usr/bin/env python3
"""Bridges Discord voice calls to the dynamic island.

Talks to the running Discord client over its local RPC socket
($XDG_RUNTIME_DIR/discord-ipc-N, Discord's documented RPC protocol) and serves
the island on $XDG_RUNTIME_DIR/island-discord.sock with the same newline-
delimited JSON the old Vencord plugin used:

  bridge -> island   {"incoming": {...} | null, "call": {...} | null,
                      "popout": {"windowId", "name", "url": str | null} | null}
  island -> bridge   {"cmd": "accept" | "decline" | "hangup" | "toggleMute"
                             | "toggleDeafen" | "startStream" | "stopStream"
                             | "previewOn" | "previewOff"}

What RPC lacks comes from elsewhere:
  - rings: the island-ring Sunbird plugin (sunbird-plugin/) posts the channels
    ringing you to 127.0.0.1:47811, with the token in
    $XDG_STATE_HOME/quickshell/discord-island-token;
  - answering a ring and starting a stream: Discord's own controls, pressed
    through accessibility (discord_a11y_press.py): the ring popup's Join Call
    or Dismiss (in Do Not Disturb there is no popup: both open the ringing DM
    and use its call view's Join Call or Dismiss), or Share
    Your Screen through to the island's picker;
  - stopping a stream and its state: the island's own portal, in
    DiscordBridge.qml;
  - a popped-out stream (Discord's "Pop Out": a window titled with the streamer's
    name, from niri's event stream): shown in the island while previewOn, as JPEG
    frames from window_relay.py at the URL in "popout".

The OAuth2 app's secret lives in ~/.config/quickshell/discord-rpc.json; the
token it earns in $XDG_STATE_HOME/quickshell/discord-rpc-token.json, mode 600.
Neither is ever logged.
"""

import asyncio
import hmac
import secrets
import json
import logging
import os
import struct
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid

CLIENT_ID = "1578759933254574283"
REDIRECT_URI = "http://127.0.0.1"
SCOPES = ["rpc", "rpc.voice.read", "rpc.voice.write"]

RUNTIME_DIR = os.environ["XDG_RUNTIME_DIR"]
ISLAND_SOCK = os.path.join(RUNTIME_DIR, "island-discord.sock")
SECRET_FILE = os.path.expanduser("~/.config/quickshell/discord-rpc.json")
STATE_DIR = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "quickshell")
TOKEN_FILE = os.path.join(STATE_DIR, "discord-rpc-token.json")

RING_PORT = 47811  # loopback only, for the island-ring plugin
RING_TOKEN_FILE = os.path.join(STATE_DIR, "discord-island-token")
RELAY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "window_relay.py")
A11Y_PRESS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "discord_a11y_press.py")
# Discord's controls, by accessible name, from its call bar to the portal request.
SHARE_STEPS = ("Share Your Screen", "Share entire screen", "Make Selection")

DISCORD_APP_ID = "com.discord.libdiscord"  # niri app_id of Discord Phoenix
CDN = "https://cdn.discordapp.com"
REFRESH_MARGIN = 24 * 3600  # refresh the token when it has less than a day left

# Channel types, https://discord.com/developers/docs/resources/channel
DM, GROUP_DM = 1, 3

# Per-channel subscriptions, swapped whenever the selected voice channel changes.
CHANNEL_EVENTS = ("SPEAKING_START", "SPEAKING_STOP", "VOICE_STATE_CREATE", "VOICE_STATE_UPDATE", "VOICE_STATE_DELETE")
GLOBAL_EVENTS = ("VOICE_SETTINGS_UPDATE", "VOICE_CHANNEL_SELECT")

log = logging.getLogger("discord-island")


# ---- OAuth2 ------------------------------------------------------------------

class AuthBlocked(Exception):
    """The user declined, or the app is misconfigured: don't prompt again until restart."""


def _token_request(fields):
    """POST to Discord's OAuth2 token endpoint. Blocking: run it in a thread."""
    with open(SECRET_FILE) as f:
        secret = f.read().strip()
    body = urllib.parse.urlencode({"client_id": CLIENT_ID, "client_secret": secret, **fields}).encode()
    req = urllib.request.Request(
        "https://discord.com/api/oauth2/token", data=body,
        headers={"Content-Type": "application/x-www-form-urlencoded", "User-Agent": "island-bridge (local, 0.1)"})
    with urllib.request.urlopen(req, timeout=15) as resp:
        tok = json.load(resp)
    tok["expires_at"] = int(time.time()) + int(tok.get("expires_in", 0))
    return tok


def load_token():
    try:
        with open(TOKEN_FILE) as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def save_token(tok):
    os.makedirs(STATE_DIR, mode=0o700, exist_ok=True)
    tmp = TOKEN_FILE + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump({k: tok[k] for k in ("access_token", "refresh_token", "expires_at", "scope") if k in tok}, f)
    os.replace(tmp, TOKEN_FILE)


# ---- RPC transport -----------------------------------------------------------

class RpcError(Exception):
    def __init__(self, data):
        super().__init__(f"{data.get('code')}: {data.get('message')}")
        self.code = data.get("code")


class RpcClosed(Exception):
    pass


class Rpc:
    """One connection to Discord's IPC socket: framed JSON, nonce-matched replies."""

    OP_HANDSHAKE, OP_FRAME, OP_CLOSE, OP_PING, OP_PONG = range(5)

    def __init__(self, on_event):
        self.on_event = on_event
        self.pending = {}
        self.reader = self.writer = None
        self.ready = None

    async def connect(self):
        last = None
        for i in range(10):
            try:
                self.reader, self.writer = await asyncio.open_unix_connection(
                    os.path.join(RUNTIME_DIR, f"discord-ipc-{i}"))
                break
            except OSError as e:
                last = e
        else:
            raise RpcClosed(f"no Discord IPC socket ({last})")
        self.ready = asyncio.get_running_loop().create_future()
        self.events = asyncio.Queue()
        self._send(self.OP_HANDSHAKE, {"v": 1, "client_id": CLIENT_ID})
        self.read_task = asyncio.create_task(self._read_loop())
        self.event_task = asyncio.create_task(self._event_loop())
        return await asyncio.wait_for(asyncio.shield(self.ready), 10)

    async def _event_loop(self):
        """Runs event handlers one at a time, in arrival order."""
        while True:
            evt, data = await self.events.get()
            try:
                await self.on_event(evt, data)
            except Exception:
                log.exception("handling %s failed", evt)

    def close(self):
        if self.writer:
            self.writer.close()
        event_task = getattr(self, "event_task", None)
        if event_task:
            event_task.cancel()
        task = getattr(self, "read_task", None)
        if task:
            if task.done():
                if not task.cancelled():
                    task.exception()  # retrieved: the session already reported it
            else:
                task.cancel()
        for fut in self.pending.values():
            if not fut.done():
                fut.set_exception(RpcClosed("connection closed"))
        self.pending.clear()

    def _send(self, op, obj):
        data = json.dumps(obj).encode()
        self.writer.write(struct.pack("<II", op, len(data)) + data)

    async def _read_loop(self):
        try:
            while True:
                op, length = struct.unpack("<II", await self.reader.readexactly(8))
                msg = json.loads(await self.reader.readexactly(length))
                if op == self.OP_PING:
                    self._send(self.OP_PONG, msg)
                elif op == self.OP_CLOSE:
                    raise RpcClosed(f"Discord closed RPC: {msg.get('code')} {msg.get('message')}")
                elif msg.get("cmd") == "DISPATCH" and msg.get("evt") == "READY":
                    if not self.ready.done():
                        self.ready.set_result(msg.get("data") or {})
                elif msg.get("nonce") in self.pending:
                    fut = self.pending.pop(msg["nonce"])
                    if not fut.done():
                        if msg.get("evt") == "ERROR":
                            fut.set_exception(RpcError(msg.get("data") or {}))
                        else:
                            fut.set_result(msg.get("data"))
                elif msg.get("cmd") == "DISPATCH":
                    # Handled by _event_loop: a handler awaiting a reply here would
                    # block the very loop that reads that reply.
                    self.events.put_nowait((msg.get("evt"), msg.get("data") or {}))
        except (asyncio.IncompleteReadError, ConnectionError) as e:
            err = RpcClosed(f"Discord went away ({e.__class__.__name__})")
        except RpcClosed as e:
            err = e
        if self.ready and not self.ready.done():
            self.ready.set_exception(err)
        for fut in self.pending.values():
            if not fut.done():
                fut.set_exception(err)
        self.pending.clear()
        raise err

    async def cmd(self, name, args=None, evt=None, timeout=10):
        nonce = str(uuid.uuid4())
        msg = {"cmd": name, "args": args or {}, "nonce": nonce}
        if evt:
            msg["evt"] = evt
        fut = asyncio.get_running_loop().create_future()
        self.pending[nonce] = fut
        self._send(self.OP_FRAME, msg)
        try:
            return await asyncio.wait_for(fut, timeout)
        finally:
            self.pending.pop(nonce, None)


# ---- the bridge --------------------------------------------------------------

def user_avatar(user):
    uid, avatar = user.get("id"), user.get("avatar")
    if not uid:
        return None
    if avatar:
        return f"{CDN}/avatars/{uid}/{avatar}.png?size=128"
    return f"{CDN}/embed/avatars/{(int(uid) >> 22) % 6}.png"


def png_icon(url):
    """A guild icon URL as a 128px PNG: Qt's Image can't always decode webp or play animated icons."""
    if not url or "/icons/" not in url:
        return url
    base = url.split("?", 1)[0]
    return base.rsplit(".", 1)[0] + ".png?size=128"


def user_name(member):
    user = member.get("user") or {}
    return member.get("nick") or user.get("global_name") or user.get("username") or "Unknown"


class Bridge:
    def __init__(self):
        self.clients = set()
        self.rpc = None
        self.auth_blocked = False
        self.channel_lock = asyncio.Lock()
        self.incoming_lock = asyncio.Lock()
        self.share_lock = asyncio.Lock()
        # From the island-ring plugin; kept across RPC reconnects, it re-posts on its own.
        self.calls = {}            # channel id -> user ids being rung, every ringing call
        self.ring_seq = 0
        self.ring_cache = {}       # channel id -> described incoming call
        self.ring_token = b""
        self.dismissed = set()     # rings the island's Decline hid
        self.ring_task = self.a11y_task = None
        self.presser = None
        self.press_id = 0
        self.press_pending = {}    # request id -> future
        self.drawing_on = False    # whether the presser keeps Discord drawing (a ring shows)
        self.windows = {}          # niri window id -> window, Discord's only
        self.popout = None         # the popped-out stream's window
        self.preview = False       # whether the island shows the pop-out
        self.relay = None          # window_relay.py while previewing
        self.relay_url = None
        self.relay_lock = asyncio.Lock()
        self.crop = None           # where the video sits in the pop-out: [x, y, w, h], 0..1
        self.crop_task = None
        self.reset()

    def reset(self):
        self.me = None
        self.mute = self.deaf = False
        self.channel = None        # {"id", "type", "name", "guild_id"}
        self.guild = None          # {"name", "icon"}
        self.members = {}          # user id -> {"name", "avatar"}
        self.dm_peer = {}          # DM channel id -> last seen other person
        self.speaking = set()
        self.started_at = None
        self.incoming = None       # described from self.ringing; RPC has no ring event

    # -- island side --

    def snapshot(self):
        call = None
        if self.channel:
            call = {
                **self.describe(),
                "startedAt": self.started_at,
                "muted": self.mute or self.deaf,
                "deafened": self.deaf,
                "video": False,
                "streaming": False,
                "speakingMe": self.me in self.speaking,
                "speakingThem": any(uid != self.me for uid in self.speaking),
            }
        popout = None
        if self.popout:
            popout = {"windowId": self.popout["id"], "name": self.popout.get("title") or "",
                      "url": self.relay_url, "crop": self.crop}
        return {"incoming": self.incoming, "call": call, "popout": popout}

    def describe(self):
        return self.describe_channel(self.channel, self.members, self.guild)

    def describe_channel(self, ch, members, guild):
        """Name and picture for a channel's call: the other person in a DM, else the channel and server."""
        out = {"channelId": ch["id"]}
        if ch["type"] == DM:
            others = [m for uid, m in members.items() if uid != self.me]
            if others:
                self.dm_peer[ch["id"]] = others[0]
            peer = self.dm_peer.get(ch["id"])
            out["name"] = peer["name"] if peer else (ch.get("name") or "Direct call")
            out["avatar"] = peer["avatar"] if peer else None
        elif ch.get("guild_id"):
            out["name"] = ch.get("name") or "Voice"
            out["subtitle"] = (guild or {}).get("name")
            out["guild"] = True
            out["avatar"] = (guild or {}).get("icon")
        else:
            out["name"] = ch.get("name") or "Group call"
            out["avatar"] = None
        return out

    async def lookup_channel(self, channel_id):
        """GET_CHANNEL (and its server) through RPC: (channel, members, guild)."""
        rpc = self.rpc
        ch = await rpc.cmd("GET_CHANNEL", {"channel_id": channel_id})
        channel = {k: ch.get(k) for k in ("id", "type", "name", "guild_id")}
        channel["id"] = channel["id"] or channel_id
        members = {}
        for member in ch.get("voice_states") or []:
            user = member.get("user") or {}
            if user.get("id"):
                members[user["id"]] = {"name": user_name(member), "avatar": user_avatar(user)}
        guild = None
        if ch.get("guild_id"):
            try:
                g = await rpc.cmd("GET_GUILD", {"guild_id": ch["guild_id"]})
                guild = {"name": g.get("name"), "icon": png_icon(g.get("icon_url"))}
            except RpcError as e:
                log.info("GET_GUILD failed: %s", e)
        return channel, members, guild

    def push(self):
        self.sync_drawing()
        line = (json.dumps(self.snapshot()) + "\n").encode()
        for w in list(self.clients):
            try:
                w.write(line)
            except Exception:
                self.clients.discard(w)

    async def serve_island(self):
        try:
            if os.path.exists(ISLAND_SOCK):
                os.unlink(ISLAND_SOCK)
        except OSError:
            pass
        server = await asyncio.start_unix_server(self._island_client, ISLAND_SOCK)
        os.chmod(ISLAND_SOCK, 0o600)
        log.info("island socket at %s", ISLAND_SOCK)
        return server

    async def _island_client(self, reader, writer):
        self.clients.add(writer)
        writer.write((json.dumps(self.snapshot()) + "\n").encode())
        try:
            while line := await reader.readline():
                try:
                    cmd = json.loads(line).get("cmd")
                except (ValueError, AttributeError):
                    continue
                try:
                    await self.command(cmd)
                except Exception as e:
                    log.warning("command %s failed: %s", cmd, e)
        except ConnectionError:
            pass
        finally:
            self.clients.discard(writer)
            writer.close()

    async def command(self, cmd):
        rpc = self.rpc
        if cmd in ("toggleMute", "toggleDeafen", "hangup", "accept") and rpc is None:
            log.info("%s ignored: not connected to Discord", cmd)
            return
        if cmd == "toggleMute":
            # Like Discord's own button: unmuting while deafened undeafens too.
            args = {"mute": False, "deaf": False} if (self.mute or self.deaf) else {"mute": True}
            self.apply_settings(await rpc.cmd("SET_VOICE_SETTINGS", args))
        elif cmd == "toggleDeafen":
            self.apply_settings(await rpc.cmd("SET_VOICE_SETTINGS", {"deaf": not self.deaf}))
        elif cmd == "hangup":
            await rpc.cmd("SELECT_VOICE_CHANNEL", {"channel_id": None})
        elif cmd in ("accept", "decline"):
            if self.incoming and not (self.a11y_task and not self.a11y_task.done()):
                self.a11y_task = asyncio.create_task(self.answer(cmd, self.incoming))
        elif cmd == "startStream":
            if not (self.a11y_task and not self.a11y_task.done()):
                self.a11y_task = asyncio.create_task(
                    self.press_in_discord("starting the stream", {"op": "steps", "names": list(SHARE_STEPS)}))
        elif cmd in ("previewOn", "previewOff"):
            self.preview = cmd == "previewOn"
            await self.sync_relay()
        elif cmd in ("stopStream", "toggleVideo"):
            # stopStream normally never gets here: DiscordBridge.qml ends the cast through the portal.
            await asyncio.to_thread(focus_discord)
        else:
            log.info("unknown command %r", cmd)
        self.push()

    async def answer(self, cmd, incoming):
        """Accept or decline a ring with Discord's own buttons.

        Accept: the ring popup's Join Call, or in Do Not Disturb (no popup) the ringing
        DM then Join Call. Decline: the popup's Dismiss, without pulling you into
        Discord; in Do Not Disturb there is nothing to press, so the island only hides it.
        """
        # The caller's name tells rings apart, but is only needed when there are several.
        several = len([c for c in self.ringing if c not in self.dismissed]) > 1
        # The island keeps showing the ring until Discord itself says it's over (the plugin
        # reports it), so it follows what Discord did; Discord also keeps drawing meanwhile.
        req = {"op": cmd, "caller": incoming["name"] if several else ""}
        status = await self.press_in_discord(f"{cmd} the call", req, quiet_status=3)
        if status == 3 and self.rpc is not None:
            # No popup: Do Not Disturb. The ring is then only in the DM's call view: open the DM
            # (RPC's SELECT_TEXT_CHANNEL changes Discord's view without taking focus), press there.
            try:
                await self.rpc.cmd("SELECT_TEXT_CHANNEL", {"channel_id": incoming["channelId"]})
                status = await self.press_in_discord(f"{cmd} the call (DM)", {**req, "call_view": True})
            except (RpcError, RpcClosed, asyncio.TimeoutError) as e:
                log.warning("%s the call: could not open the DM: %s", cmd, e)
                status = -1
        if status != 0 and cmd == "decline":
            # Discord couldn't be made to decline: at least stop showing it.
            self.dismissed.add(incoming["channelId"])
            await self.update_incoming()
            self.push()

    # -- popped-out streams: found through niri, relayed by window_relay.py --

    async def watch_niri(self):
        """Follows niri's windows for Discord's pop-outs (titled with the streamer's name;
        Discord's main window is "<place> - Discord")."""
        while True:
            try:
                proc = await asyncio.create_subprocess_exec(
                    "niri", "msg", "--json", "event-stream",
                    stdin=asyncio.subprocess.DEVNULL, stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.DEVNULL, limit=1 << 22)
                while line := await proc.stdout.readline():
                    try:
                        event = json.loads(line)
                    except ValueError:
                        continue
                    if "WindowsChanged" in event:
                        self.windows = {w["id"]: w for w in event["WindowsChanged"]["windows"]
                                        if w.get("app_id") == DISCORD_APP_ID}
                    elif "WindowOpenedOrChanged" in event:
                        w = event["WindowOpenedOrChanged"]["window"]
                        if w.get("app_id") == DISCORD_APP_ID:
                            self.windows[w["id"]] = w
                    elif "WindowClosed" in event:
                        self.windows.pop(event["WindowClosed"]["id"], None)
                    else:
                        continue
                    await self.update_popout()
                await proc.wait()
            except OSError as e:
                log.warning("niri event stream: %s", e)
            self.windows = {}
            await self.update_popout()
            await asyncio.sleep(5)

    async def update_popout(self):
        popouts = [w for w in self.windows.values()
                   if (w.get("title") or "").strip() not in ("", "Discord")
                   and not w["title"].endswith(" - Discord")]
        popout = max(popouts, key=lambda w: w["id"], default=None)  # the newest
        old = self.popout
        self.popout = popout
        if (old or {}).get("id") != (popout or {}).get("id"):
            log.info("pop-out %s", "opened" if popout else "closed")
            await self.sync_relay()
        key = lambda w: (w["id"], w.get("title")) if w else None
        if key(old) != key(popout):
            self.push()

    async def sync_relay(self):
        """Runs the relay for the pop-out while the island shows it."""
        async with self.relay_lock:
            want = self.popout["id"] if self.popout and self.preview else None
            running = self.relay and self.relay[1]
            if want == running:
                return
            if self.crop_task:
                self.crop_task.cancel()
                self.crop_task, self.crop = None, None
            if self.relay:
                proc = self.relay[0]
                self.relay, self.relay_url = None, None
                proc.stdin.close()  # it stops its cast and exits
                try:
                    await asyncio.wait_for(proc.wait(), 3)
                except asyncio.TimeoutError:
                    proc.kill()
                    await proc.wait()
                self.push()
            if want is None:
                return
            token = secrets.token_urlsafe(24)
            proc = await asyncio.create_subprocess_exec(
                sys.executable, "-I", RELAY, str(want), env={**os.environ, "RELAY_TOKEN": token},
                stdin=asyncio.subprocess.PIPE, stdout=asyncio.subprocess.PIPE)  # stderr: the journal
            try:
                port = json.loads(await asyncio.wait_for(proc.stdout.readline(), 10))["port"]
            except (asyncio.TimeoutError, ValueError, KeyError, TypeError):
                log.warning("the stream relay didn't start")
                proc.kill()
                await proc.wait()
                return
            self.relay = (proc, want)
            self.relay_url = f"http://127.0.0.1:{port}/{token}/frame"
            asyncio.create_task(self._relay_exited(proc))
            self.crop_task = asyncio.create_task(self.track_crop(want))
            log.info("relaying the pop-out")
            self.push()

    async def track_crop(self, window_id):
        """Keeps self.crop on the pop-out's video (Discord's `video` element), which moves
        as the pop-out's layout changes (people joining, full screen, resizing)."""
        while True:
            window = self.windows.get(window_id) or {}
            width, height = (window.get("layout") or {}).get("window_size") or (0, 0)
            reply = await self.presser_request({"op": "video_rect", "window": window.get("title") or ""}, 10)
            crop = None
            if reply and reply.get("rect") and width and height:
                x, y, w, h = reply["rect"]
                crop = [round(v, 4) for v in (x / width, y / height, w / width, h / height)]
            if crop != self.crop:
                self.crop = crop
                self.push()
            await asyncio.sleep(3)

    async def _relay_exited(self, proc):
        await proc.wait()
        if self.relay and self.relay[0] is proc:
            log.warning("the stream relay exited (%s)", proc.returncode)
            self.relay, self.relay_url = None, None
            self.push()

    # -- the presser: discord_a11y_press.py --serve, one long-lived process --

    async def run_presser(self):
        """Keeps the presser running; it answers JSON lines by id."""
        while True:
            proc = await asyncio.create_subprocess_exec(
                sys.executable, "-I", A11Y_PRESS, "--serve",
                stdin=asyncio.subprocess.PIPE, stdout=asyncio.subprocess.PIPE)  # stderr: the journal
            self.presser = proc
            self.drawing_on = False
            self.sync_drawing()
            while line := await proc.stdout.readline():
                try:
                    reply = json.loads(line)
                except ValueError:
                    continue
                fut = self.press_pending.pop(reply.get("id"), None)
                if fut and not fut.done():
                    fut.set_result(reply)
            await proc.wait()
            self.presser = None
            for fut in self.press_pending.values():
                if not fut.done():
                    fut.set_result({"status": -1, "message": "the presser exited"})
            self.press_pending.clear()
            log.warning("presser exited (%s), restarting", proc.returncode)
            await asyncio.sleep(2)

    def presser_send(self, req):
        proc = self.presser
        if proc is None or proc.stdin.is_closing():
            return False
        proc.stdin.write((json.dumps(req) + "\n").encode())
        return True

    def sync_drawing(self):
        """Keeps hidden Discord drawing while a ring shows, so its popup is already in the
        accessibility tree when Accept or Decline is pressed."""
        want = self.incoming is not None
        if want != self.drawing_on and self.presser_send({"op": "drawing", "on": want}):
            self.drawing_on = want

    async def presser_request(self, req, timeout=45):
        """Sends one request to the presser: its reply, or None (not running, timed out)."""
        self.press_id += 1
        req = {**req, "id": self.press_id}
        fut = asyncio.get_running_loop().create_future()
        self.press_pending[req["id"]] = fut
        if not self.presser_send(req):
            self.press_pending.pop(req["id"], None)
            return None
        try:
            return await asyncio.wait_for(fut, timeout)
        except asyncio.TimeoutError:
            self.press_pending.pop(req["id"], None)
            return None

    async def press_in_discord(self, what, req, quiet_status=None):
        """Presses Discord's own controls through accessibility: the presser's status.

        Discord stays where it is. (A cast started this way is credited to whichever
        window has focus; DiscordBridge.qml recognises it by when it appears.)
        """
        reply = await self.presser_request(req)
        if reply is None:
            log.warning("%s: no answer from the presser", what)
            return -1
        if reply.get("status") == quiet_status:
            log.info("%s: %s", what, reply.get("message"))
        elif reply.get("status"):
            log.warning("%s failed: %s", what, reply.get("message"))
        else:
            log.info("done: %s (%s)", what, reply.get("message"))
        return reply.get("status")

    # -- rings, from the island-ring plugin --

    async def serve_rings(self):
        try:
            with open(RING_TOKEN_FILE) as f:
                self.ring_token = f.read().strip().encode()
        except OSError:
            log.warning("no %s: incoming calls won't show", RING_TOKEN_FILE)
            return None
        server = await asyncio.start_server(self._ring_client, "127.0.0.1", RING_PORT)
        log.info("ring listener on 127.0.0.1:%d", RING_PORT)
        return server

    async def _ring_client(self, reader, writer):
        status = 400
        try:
            head = await asyncio.wait_for(reader.readuntil(b"\r\n\r\n"), 5)
            lines = head.decode("latin-1").split("\r\n")
            method, path, _ = lines[0].split(" ", 2)
            headers = {k.strip().lower(): v.strip() for k, v in (l.split(":", 1) for l in lines[1:] if ":" in l)}
            length = int(headers.get("content-length", "0"))
            if method != "POST" or path != "/ring":
                status = 404
            elif not hmac.compare_digest(headers.get("x-island-token", "").encode(), self.ring_token):
                status = 403
            elif 0 < length <= 65536:
                body = json.loads(await asyncio.wait_for(reader.readexactly(length), 5))
                seq = int(body.get("seq", 0))
                calls = {str(ch): [str(u) for u in users] for ch, users in (body.get("calls") or {}).items()}
                status = 204
                if seq > self.ring_seq:
                    if not self.ring_seq:
                        log.info("island-ring plugin connected")
                    self.ring_seq = seq
                    self.ring_task = asyncio.create_task(self.on_calls(calls))
        except Exception as e:
            log.debug("bad ring request: %r", e)
        if status != 204:
            log.warning("ring request refused (HTTP %d)", status)
        reason = {204: "No Content", 400: "Bad Request", 403: "Forbidden", 404: "Not Found"}[status]
        try:
            writer.write(f"HTTP/1.1 {status} {reason}\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".encode())
            await writer.drain()
        except ConnectionError:
            pass
        writer.close()

    @property
    def ringing(self):
        """Channels whose call rings you, oldest first. The plugin reports every ringing
        call (every signed-in account's client reaches it); RPC says which user is you."""
        return [ch for ch, users in self.calls.items() if self.me and self.me in users]

    async def on_calls(self, calls):
        before = self.ringing
        self.calls = calls
        ringing = self.ringing
        if ringing != before:
            log.info("calls ringing you: %d", len(ringing))
        self.ring_cache = {c: d for c, d in self.ring_cache.items() if c in calls}
        self.dismissed &= set(ringing)  # a dismissed call shows again if it rings anew
        await self.update_incoming()
        self.push()

    async def update_incoming(self):
        """The newest ring that isn't the call you're in, named through RPC when connected."""
        async with self.incoming_lock:
            current = self.channel["id"] if self.channel else None
            pending = [c for c in self.ringing if c != current and c not in self.dismissed]
            if not pending:
                self.incoming = None
                return
            cid = pending[-1]
            desc = self.ring_cache.get(cid)
            if desc is None and self.rpc:
                try:
                    desc = self.describe_channel(*await self.lookup_channel(cid))
                    self.ring_cache[cid] = desc
                except (RpcError, RpcClosed, asyncio.TimeoutError) as e:
                    log.info("could not look up the ringing channel: %s", e)
            self.incoming = desc or {"channelId": cid, "name": "Incoming call", "avatar": None}

    # -- Discord side --

    def apply_settings(self, data):
        if data:
            self.mute = bool(data.get("mute", self.mute))
            self.deaf = bool(data.get("deaf", self.deaf))

    async def on_event(self, evt, data):
        if evt == "VOICE_SETTINGS_UPDATE":
            self.apply_settings(data)
        elif evt == "VOICE_CHANNEL_SELECT":
            await self.set_channel(data.get("channel_id"))
        elif evt in ("SPEAKING_START", "SPEAKING_STOP"):
            if self.channel and data.get("channel_id", self.channel["id"]) == self.channel["id"]:
                uid = data.get("user_id")
                (self.speaking.add if evt == "SPEAKING_START" else self.speaking.discard)(uid)
        elif evt in ("VOICE_STATE_CREATE", "VOICE_STATE_UPDATE"):
            self.add_member(data)
        elif evt == "VOICE_STATE_DELETE":
            uid = (data.get("user") or {}).get("id")
            self.members.pop(uid, None)
            self.speaking.discard(uid)
        else:
            return
        self.push()

    def add_member(self, member):
        user = member.get("user") or {}
        if user.get("id"):
            self.members[user["id"]] = {"name": user_name(member), "avatar": user_avatar(user)}

    async def set_channel(self, channel_id):
        # Startup and VOICE_CHANNEL_SELECT can race; one switch at a time.
        async with self.channel_lock:
            await self._set_channel(channel_id)

    async def _set_channel(self, channel_id):
        rpc = self.rpc
        old = self.channel["id"] if self.channel else None
        if channel_id == old:
            return
        if old:
            for evt in CHANNEL_EVENTS:
                try:
                    await rpc.cmd("UNSUBSCRIBE", {"channel_id": old}, evt=evt)
                except RpcError:
                    pass
        self.channel, self.guild, self.members, self.speaking, self.started_at = None, None, {}, set(), None
        if not channel_id:
            return
        self.channel, self.members, self.guild = await self.lookup_channel(channel_id)
        self.started_at = int(time.time() * 1000)
        for evt in CHANNEL_EVENTS:
            await rpc.cmd("SUBSCRIBE", {"channel_id": channel_id}, evt=evt)
        # A ring for the call you just joined is over.
        await self.update_incoming()

    async def authenticate(self, rpc):
        """AUTHENTICATE with the stored token, refreshing it or prompting in Discord when needed."""
        tok = load_token()
        if tok and tok.get("expires_at", 0) - time.time() < REFRESH_MARGIN:
            try:
                tok = await asyncio.to_thread(_token_request, {"grant_type": "refresh_token",
                                                               "refresh_token": tok["refresh_token"]})
                save_token(tok)
                log.info("token refreshed")
            except urllib.error.HTTPError as e:
                if e.code in (400, 401):
                    log.warning("refresh rejected (HTTP %s), will ask for a new authorization", e.code)
                    tok = None
                else:
                    raise
        if tok:
            try:
                return await rpc.cmd("AUTHENTICATE", {"access_token": tok["access_token"]})
            except RpcError as e:
                log.warning("stored token refused (%s), will ask for a new authorization", e)
        if self.auth_blocked:
            raise AuthBlocked("authorization was declined; restart the service to ask again")
        log.info("asking for authorization in Discord")
        try:
            code = (await rpc.cmd("AUTHORIZE", {"client_id": CLIENT_ID, "scopes": SCOPES}, timeout=300))["code"]
        except (RpcError, asyncio.TimeoutError) as e:
            self.auth_blocked = True
            raise AuthBlocked(f"authorization failed: {e}")
        tok = await asyncio.to_thread(_token_request, {"grant_type": "authorization_code", "code": code,
                                                       "redirect_uri": REDIRECT_URI})
        save_token(tok)
        return await rpc.cmd("AUTHENTICATE", {"access_token": tok["access_token"]})

    async def session(self):
        rpc = Rpc(self.on_event)
        try:
            await rpc.connect()
            auth = await self.authenticate(rpc)
            self.rpc = rpc
            self.me = (auth.get("user") or {}).get("id")
            self.apply_settings(await rpc.cmd("GET_VOICE_SETTINGS"))
            for evt in GLOBAL_EVENTS:
                await rpc.cmd("SUBSCRIBE", {}, evt=evt)
            selected = await rpc.cmd("GET_SELECTED_VOICE_CHANNEL")
            await self.set_channel(selected.get("id") if selected else None)
            await self.update_incoming()  # name rings that came in while disconnected
            log.info("connected to Discord")
            self.push()
            await rpc.read_task
        finally:
            rpc.close()
            self.rpc = None
            self.reset()
            self.push()

    async def run(self):
        # AT-SPI stays on (also the session default, toolkit-accessibility): Discord's tree
        # is then always built when a button needs pressing.
        if not await asyncio.to_thread(get_a11y):
            await asyncio.to_thread(set_a11y, True)
            log.info("switched AT-SPI on")
        await self.serve_island()
        await self.serve_rings()
        self.presser_task = asyncio.create_task(self.run_presser())
        self.niri_task = asyncio.create_task(self.watch_niri())
        delay = 2
        while True:
            started = time.monotonic()
            try:
                await self.session()
            except AuthBlocked as e:
                log.error("%s", e)
                delay = 300
            except (RpcClosed, OSError, asyncio.TimeoutError, RpcError, urllib.error.URLError) as e:
                log.info("not connected: %s", e)
            except Exception:
                log.exception("session crashed")
            if time.monotonic() - started > 60:
                delay = 2
            await asyncio.sleep(delay)
            delay = min(delay * 2, 30) if delay < 300 else delay


A11Y_STATUS = ["org.a11y.Bus", "/org/a11y/bus", "org.a11y.Status", "IsEnabled"]


def get_a11y():
    try:
        out = subprocess.run(["busctl", "--user", "get-property", *A11Y_STATUS],
                             capture_output=True, text=True, timeout=5).stdout
        return out.strip() == "b true"
    except (OSError, subprocess.SubprocessError):
        return None  # unknown: leave it alone


def set_a11y(on):
    try:
        subprocess.run(["busctl", "--user", "set-property", *A11Y_STATUS, "b", "true" if on else "false"],
                       timeout=5, check=True)
    except (OSError, subprocess.SubprocessError) as e:
        log.warning("could not switch AT-SPI %s: %s", "on" if on else "off", e)


def focus_discord():
    """Bring Discord's window to the front (niri)."""
    try:
        out = subprocess.run(["niri", "msg", "--json", "windows"], capture_output=True, timeout=2, check=True).stdout
        for w in json.loads(out):
            if w.get("app_id") == DISCORD_APP_ID:
                subprocess.run(["niri", "msg", "action", "focus-window", "--id", str(w["id"])], timeout=2)
                return
    except (OSError, ValueError, subprocess.SubprocessError) as e:
        log.info("could not focus Discord: %s", e)


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    try:
        asyncio.run(Bridge().run())
    except KeyboardInterrupt:
        pass
