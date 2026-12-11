pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: bridge

    property var state: null
    readonly property var incoming: state?.incoming?.channelId ? state.incoming : null
    readonly property var call: state?.call?.channelId ? state.call : null
    // Discord's stream goes through the island's portal, which knows when it runs
    // and can end it. The portal credits a cast to the focused window, and a share
    // started from the island leaves Discord unfocused, so the first new cast after
    // asking for one is taken as Discord's.
    property string shareCastId: ""
    property var castsBeforeShare: null     // cast ids running when the island asked to share
    property double shareAskedAt: 0
    readonly property var discordCast: PortalBridge.activeCasts.find(
        c => c.id === shareCastId || /discord/i.test(c.app_id ?? "")) ?? null
    readonly property bool screensharing: !!state?.call?.streaming || discordCast !== null

    // ---- popped-out stream preview ------------------------------------------
    // A Discord pop-out (someone's stream in its own window), relayed as JPEG frames
    // while a stream view shows it: views add themselves to previewViewers.
    readonly property var popout: state?.popout?.windowId ? state.popout : null
    readonly property string previewUrl: popout?.url ?? ""
    property int previewViewers: 0
    readonly property bool previewWanted: previewViewers > 0 && popout !== null
    readonly property bool online: state !== null
    onPreviewWantedChanged: if (online) send(previewWanted ? "previewOn" : "previewOff")
    onOnlineChanged: if (online && previewWanted) send("previewOn")

    Connections {
        target: PortalBridge
        function onCastsChanged() {
            if (!bridge.castsBeforeShare) return
            if (Date.now() - bridge.shareAskedAt > 60000) { bridge.castsBeforeShare = null; return }
            const fresh = PortalBridge.activeCasts.find(c => !bridge.castsBeforeShare.includes(c.id))
            if (fresh) {
                bridge.shareCastId = fresh.id
                bridge.castsBeforeShare = null
            }
        }
    }

    function send(cmd) {
        if (cmd === "stopStream" && discordCast) {
            PortalBridge.stopCast(discordCast.id)
            return
        }
        if (cmd === "startStream") {
            castsBeforeShare = PortalBridge.casts.map(c => c.id)
            shareAskedAt = Date.now()
        }
        sock.write(JSON.stringify({ cmd: cmd }) + "\n")
        sock.flush()
    }

    Socket {
        id: sock
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/island-discord.sock"
        connected: true
        parser: SplitParser {
            onRead: data => { try { bridge.state = JSON.parse(data) } catch (e) {} }
        }
        onConnectedChanged: if (!connected) bridge.state = null
    }

    // The bridge sends its state as soon as it accepts a connection, so no state
    // means not connected, even when a refused first attempt left `connected` set.
    Timer {
        interval: 10000
        repeat: true
        running: !sock.connected || bridge.state === null
        onTriggered: { sock.connected = false; sock.connected = true }
    }

    // ---- call duration ----------------------------------------------------
    property real now: Date.now()

    readonly property string durationText: {
        if (!call?.startedAt) return "00:00"
        const total = Math.max(0, Math.floor((now - call.startedAt) / 1000))
        const pad = n => String(n).padStart(2, "0")
        const h = Math.floor(total / 3600)
        const m = Math.floor(total / 60) % 60
        const s = total % 60
        return h > 0 ? pad(h) + ":" + pad(m) + ":" + pad(s) : pad(m) + ":" + pad(s)
    }

    Timer {
        interval: 1000
        repeat: true
        running: bridge.call !== null
        triggeredOnStart: true
        onTriggered: bridge.now = Date.now()
    }
}
