# Quickshell config: dynamic island (niri, Wayland)

Personal Quickshell (0.3.x) shell for niri. Not a git repo: there is no undo, so look before overwriting.

## Layout

- `shell.qml`: root. Instantiates `DynamicIsland`, the IPC handlers and the singletons that must exist from startup (notifications, file chooser, screencast).
- `bar/Island.qml`: the island. A **view table**, one entry per view: `{ id, compact: Qt.size, expanded: Qt.size, active: () => bool, autoExpand, bubble, bubbleRank, outline }`. Order is priority. Each id has `components/compact/<Id>Compact.qml` and `components/expanded/<Id>Expanded.qml` (`components/bubble/` for bubbles).
- `components/bridges/`: singletons talking to outside processes over sockets: `DiscordBridge`, `PortalBridge` (the island's own xdg-desktop-portal backend), `SongrecBridge`.
- `modules/M*.qml`: feature singletons (media, notifications, clipboard, email codes, assistant, ...).
- `ipc/`: `qs ipc call island|assistant <fn>` targets. There is no reload over IPC.
- `scripts/`: Python helpers (stdlib, or system `python-gobject`). Run them with `python3 -I`.
- `sunbird-plugin/`: the Rust/WASM Discord plugin (see below).
- Outside this folder: the portal backend is `~/.local/share/island-portal/island_portal.py` (`island-portal.service`).

## Discord integration (Discord Phoenix + Sunbird)

Discord is **Discord Phoenix** (native Rust client, an AppImage in `~/Downloads`) with the **Sunbird** mod (`~/.local/share/sunbird/`, loader `libphoenix.so`; plugins in `~/.local/share/discord-phoenix/sunbird/plugins/`). The old Vencord/Equicord plugin (`~/dev/Equicord/src/userplugins/islandBridge`) is obsolete. niri app_id: `com.discord.libdiscord`.

The island talks to `$XDG_RUNTIME_DIR/island-discord.sock` (newline-delimited JSON: `{incoming, call}` out, `{cmd}` in). Behind it:

| Piece | What it does |
|---|---|
| `scripts/discord_island_bridge.py`, `island-discord.service` | Owns the socket. Discord's **official local RPC** (`discord-ipc-0`): call state, mute/deafen, speaking, hang up. Listens on `127.0.0.1:47811` for rings. |
| `sunbird-plugin/island-ring` | Sunbird WASM plugin: watches the gateway's `CALL_CREATE/UPDATE/DELETE` (read-only) and posts **every** ringing call with the users it rings (`{"seq", "calls": {channel: [users]}}`) to the bridge, with a shared token. The bridge keeps the ones ringing the RPC user. RPC has no ring event. |
| `scripts/discord_a11y_press.py` | Presses Discord's own buttons through AT-SPI (accessibility): accept/decline a ring, Share Your Screen. Runs as a **long-lived child of the bridge** (`--serve`, JSON lines with ids on stdin/stdout); also usable by hand (`--accept`, `--decline`, or button names). Keeps hidden Discord drawing with a niri window cast (frames dropped by a separate `gst-launch-1.0`, killed when done) **for as long as a ring shows** and during presses, so the ring popup is already in the tree when a button is pressed. |
| AT-SPI always on | The user wants accessibility permanently on: `gsettings org.gnome.desktop.interface toolkit-accessibility true`, and the bridge switches `org.a11y.Status IsEnabled` on at start if it isn't. Discord's tree is then already built when a button is pressed. Don't switch it off. |
| `scripts/window_relay.py`, `DiscordStreamExpanded.qml` | Stream preview. The bridge watches `niri msg --json event-stream` for a Discord **pop-out** (same app_id, title = the streamer's name, no " - Discord" suffix). While a `discordStream` view exists (`DiscordBridge.previewViewers`, `previewOn`/`previewOff`), it runs the relay: niri window cast → separate `gst-launch-1.0` JPEG encoder → latest frame at `http://127.0.0.1:<random port>/<random token>/frame?c=<viewer>` (each viewer is tracked separately; both screens load the view). QML shows it with **two Images taking turns** rather than Qt Multimedia (~60 MB rather than ~215 MB). It crops to Discord's `video` element in the pop-out (presser op `video_rect`, re-read every 3 s; the bridge passes it as `popout.crop` fractions). |
| `DiscordBridge.qml` + `PortalBridge` | Stream state and Stop come from the island's portal (`activeCasts`, `stopCast`), not Discord. |

Secrets (mode 600, never print or log them):
- `~/.config/quickshell/discord-rpc.json`: OAuth2 client secret (raw text, not JSON).
- `~/.local/state/quickshell/discord-rpc-token.json`: RPC token, refreshed by the bridge.
- `~/.local/state/quickshell/discord-island-token`: plugin ↔ bridge token, **compiled into the plugin**: rebuild and reinstall the plugin if it changes.

Build the plugin: `sunbird-plugin/build.sh` (Sunbird's `plugin-pack` from `~/.cargo/bin`, pinned `nightly-2026-11-20`; `tools/wasm-opt` is a pass-through stand-in because binaryen isn't installed). Install by copying `out/island-ring.wasm` (mode 600) into Sunbird's plugins folder, then reload plugins in Discord. Plugin logs only show in Sunbird DevTools (Ctrl+Shift+X in Discord).

## Pitfalls

### Discord / Sunbird
- **Never send guessed or malformed requests to Discord.** Account safety comes first. Sunbird's `discord-write.command()` (same in JS) polls a libdiscord command **once and drops it**: anything that awaits the network may be cut off half-sent. Don't use it for actions; use RPC, or press Discord's own UI through accessibility.
- Sunbird's debug shell (`127.0.0.1:4242`, `/eval`) is dev-only and full-access: never build on it.
- RPC voice scopes (`rpc.voice.*`) only authorize for the **owner of the OAuth app** (otherwise `invalid_scope`). `SELECT_VOICE_CHANNEL` on a DM only opens the DM; it doesn't join a DM call.
- Phoenix shows **no ring popup in Do Not Disturb**: the ring is only on the DM list entry ("<name> , …, Incoming Call") and in the DM's call view, with sibling buttons "Join Call" and "Dismiss". Popup when online: dialog "<name> Incoming Call..." with buttons "Dismiss" and "Join Call".
- **AT-SPI "click" on a list/sidebar entry (tree item) does nothing** (returns success, no navigation). To open a DM use RPC `SELECT_TEXT_CHANNEL {channel_id}`: it switches Discord's view **without taking focus** (verified on niri). The bridge does this for Do Not Disturb rings, then presses the call view's button. The share flow is "Share Your Screen" → radio "Share entire screen" → "Make Selection" (enabled only after the selection lands).
- Right after AT-SPI is switched on, Discord's tree is **partial for a few seconds**: poll for controls (≈10 s), never a fixed short wait.
- While Discord is hidden, some state reaches its tree (e.g. the Mute toggle) but **dialogs and popups don't update until it redraws** (the share dialog's "Make Selection" stayed unpressable). Keep it drawing with a niri window cast rather than focusing it, since focusing disturbs the user's workspace.
- The portal credits a cast to the **focused window**, so a share started from the island isn't labelled Discord: `DiscordBridge.qml` takes the first new cast after `startStream` as Discord's.
- **Phoenix is signed in to two accounts** (the main one and the alt that's used to test calls). Sunbird runs a client per account, so `host::current_user()` and gateway events can belong to either. Never decide "who is me" in the plugin: the bridge knows from RPC (`AUTHENTICATE`'s user). The `READY` event may not reach plugins on this build either.
- Phoenix logs (`~/.local/state/discord-phoenix/logs/*.log`, JSON lines) use **UTC** timestamps and may hold private data: grep narrowly.
- Discord doesn't post desktop notifications for incoming calls.

- **GStreamer's `pipewiresrc` takes ~30 s to go to NULL** (even after niri's cast session is stopped). Run the consumer as a separate `gst-launch-1.0` process and kill it; never shut it down in-process, or presses hang and the bridge ignores new ones meanwhile.
- Measured: with the cast running, the ring popup reaches the tree in ~1.5 s; without it, never (while Discord is hidden). A full walk of Discord's tree is ~0.3 s (≈700 nodes); popups are dialogs right under the window frame, so search those shallowly.

- **niri barely redraws hidden windows, even while casting them** (frame callbacks throttled): a cast of a hidden window gets ~1–10 fps, a visible one the full rate (measured 60 fps). That's why the stream preview is choppy; the fix is in niri (send frame callbacks to cast windows at the cast's rate).
- gst-launch-1.0 quotes an argv entry containing spaces: pass `pipewiresrc`, `path=N` as **separate arguments**, or it fails with "syntax error".
- Quickshell 0.3.2's `ScreencopyView` can't capture a single window on niri ("non captureable object": toplevel capture is Hyprland-only there), although niri has ext-image-copy-capture.
- The pop-out's accessibility tree has the video's box (`video` role), "Stop Watching", "Full Screen", "Return to Discord", and quality labels ("720p", "30FPS").

### Quickshell
- **Quickshell's file watch can miss edits that replace the file** (write to a temp file + rename). After editing QML, check `qs log --log-times | grep 'Configuration Loaded'`; if it didn't reload, write the file in place or ask the user to reload Quickshell. `touch` doesn't trigger a reload.
- `Socket { connected: true }`: a **refused first connection can leave `connected` true**, so a retry timer gated on `!connected` never runs. Also gate on "no data received yet".
- `qs log` is the place for QML errors; reported line numbers can be stale right after a hot reload.

### Shell / system
- `pgrep -f`/`pkill -f` with a pattern that's also in your own command line matches (and kills) your own shell. Use PID files.
- `grep` on binaries may print nothing here: use `LC_ALL=C /usr/bin/grep -a`.
- Discord's AppImage mounts at a new `/tmp/.mount_discor*/` path on every launch.
- Build Rust with limited jobs (`CARGO_BUILD_JOBS=4`, `nice`); the machine has 12 cores and 15 GB of RAM, shared with the desktop.

## Open items

- Rings were caught only sometimes, explained by the two accounts (fixed by moving "me" to the bridge). Confirm with a few calls; the plugin logs "<EVENT>: N ringing call(s)" in Sunbird DevTools.
- Stream preview works (Discord pop-out → island) but at ~10 fps until niri sends frame callbacks to hidden cast windows; maybe a niri patch in the user's fork. Ideas: a Stop Watching button (pop-out's own button through AT-SPI).
