pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Talks to the island_portal.py sidecar (file chooser / app chooser / screencast).
Singleton {
    id: bridge

    // The pending portal request, or null.
    property var request: null

    // Screen shares currently running: [{ id, app_id, kind: "monitor"|"window", label }]
    property var casts: []
    // The ones something is actually watching (apps may keep an idle session open).
    readonly property var activeCasts: casts.filter(c => c.active !== false)

    function send(obj) {
        sock.write(JSON.stringify(obj) + "\n")
        sock.flush()
    }

    function accept(uris) {
        if (!request) return
        send({ type: "result", id: request.id, uris: uris })
        request = null
    }

    // Screencast picker answer.
    function acceptSource(kind, id) {
        if (!request) return
        send({ type: "result", id: request.id, source: { kind: kind, id: id } })
        request = null
    }

    function stopCast(id) {
        send({ type: "stop", id: id })
    }

    function cancel() {
        if (!request) return
        send({ type: "cancel", id: request.id })
        request = null
    }

    Socket {
        id: sock
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/island-portal.sock"
        connected: true

        parser: SplitParser {
            onRead: data => {
                let req
                try { req = JSON.parse(data) } catch (e) { return }

                if (["open", "save", "appchooser", "screencast"].includes(req.type)) {
                    bridge.cancel()   // don't leave an older request hanging
                    bridge.request = req
                } else if (req.type === "close" && bridge.request?.id === req.id) {
                    bridge.request = null
                } else if (req.type === "casting") {
                    bridge.casts = bridge.casts.filter(c => c.id !== req.id).concat([req])
                } else if (req.type === "cast-ended") {
                    bridge.casts = bridge.casts.filter(c => c.id !== req.id)
                }
            }
        }

        onConnectedChanged: if (!connected) {
            bridge.request = null
            bridge.casts = []   // the sidecar resends running casts when we reconnect
        }
    }

    Timer {
        interval: 10000
        repeat: true
        running: !sock.connected
        onTriggered: { sock.connected = false; sock.connected = true }
    }
}
