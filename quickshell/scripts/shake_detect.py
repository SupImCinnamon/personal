#!/usr/bin/env python3
"""
Global "shake while holding left button" detector for Wayland (reads evdev directly).

Requires: python-evdev  (pip install evdev), and read access to /dev/input/event*
(add yourself to the `input` group, or use a udev rule).

Fires CMD_SHAKE once per shake, and CMD_END when the button is released after a shake.
"""
import asyncio
import subprocess
import time
from collections import deque

import evdev
from evdev import ecodes as e

# ---- tuning -------------------------------------------------------------
WINDOW = 0.6          # seconds in which the reversals must happen
MIN_SEGMENT = 30      # min motion (device units) in one direction to count as a stroke
REVERSALS = 4         # direction changes needed to count as a shake
COOLDOWN = 1.0        # seconds before another shake can fire

CMD_SHAKE = ["qs", "ipc", "call", "island", "shake"]
CMD_END = ["qs", "ipc", "call", "island", "release"]   # set to None to disable
# -------------------------------------------------------------------------

held = set()          # devices currently holding BTN_LEFT
shaking = False
last_fire = 0.0
reversals = deque()
direction = 0
segment = 0


def run(cmd):
    if cmd:
        subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def reset_tracking():
    global direction, segment
    reversals.clear()
    direction = 0
    segment = 0


def on_motion(dx):
    """Feed one relative X movement; returns True when a shake is detected."""
    global direction, segment
    if dx == 0:
        return False
    d = 1 if dx > 0 else -1
    if direction == 0 or d == direction:
        direction = d
        segment += abs(dx)
        return False
    # direction flipped
    if segment >= MIN_SEGMENT:
        now = time.monotonic()
        reversals.append(now)
        while reversals and now - reversals[0] > WINDOW:
            reversals.popleft()
    direction = d
    segment = abs(dx)
    return len(reversals) >= REVERSALS


def on_button(path, pressed):
    global shaking
    if pressed:
        held.add(path)
        reset_tracking()
    else:
        held.discard(path)
        if not held:
            reset_tracking()
            if shaking:
                shaking = False
                run(CMD_END)


async def watch(dev):
    global shaking, last_fire
    async for ev in dev.async_read_loop():
        if ev.type == e.EV_KEY and ev.code == e.BTN_LEFT:
            on_button(dev.path, ev.value == 1)
        elif ev.type == e.EV_REL and ev.code == e.REL_X and held:
            if on_motion(ev.value) and not shaking:
                now = time.monotonic()
                if now - last_fire >= COOLDOWN:
                    last_fire = now
                    shaking = True
                    reset_tracking()
                    run(CMD_SHAKE)


def pointer_devices():
    for path in evdev.list_devices():
        dev = evdev.InputDevice(path)
        caps = dev.capabilities()
        rel = caps.get(e.EV_REL, [])
        keys = caps.get(e.EV_KEY, [])
        if e.REL_X in rel and e.BTN_LEFT in keys:
            yield dev


async def main():
    devs = list(pointer_devices())
    if not devs:
        raise SystemExit("No pointer devices found (check permissions on /dev/input).")
    await asyncio.gather(*(watch(d) for d in devs))


if __name__ == "__main__":
    asyncio.run(main())