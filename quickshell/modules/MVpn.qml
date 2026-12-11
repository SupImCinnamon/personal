pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Proton VPN CLI (protonvpn 1.0.x) state and connect/disconnect.
Singleton {
    id: root

    // unknown | disconnected | connecting | connected | disconnecting | error
    property string status: "unknown"

    readonly property bool connected: status === "connected"
    readonly property bool busy: status === "connecting" || status === "disconnecting"

    readonly property string detail: {
        switch (status) {
        case "connected": return "Connected"
        case "disconnected": return "Disconnected"
        case "connecting": return "Connecting…"
        case "disconnecting": return "Disconnecting…"
        case "error": return "Unavailable"
        default: return "Checking…"
        }
    }

    // `protonvpn status` is a Python process that burns ~1s of CPU, so don't
    // run it every time the panel opens.
    property double lastCheckAt: 0

    function refresh(force) {
        const now = Date.now()
        if (statusProc.running) return
        if (!force && status !== "error" && now - lastCheckAt < 60000) return
        lastCheckAt = now
        statusProc.running = true
    }

    // Proton VPN Free is limited to these countries; "Fastest" picks for you.
    readonly property var freeCountries: [
        { code: "", name: "Fastest server" },
        { code: "US", name: "United States" },
        { code: "NL", name: "Netherlands" },
        { code: "JP", name: "Japan" },
        { code: "RO", name: "Romania" },
        { code: "PL", name: "Poland" }
    ]

    function toggle() {
        if (busy) return
        actionProc.country = ""
        actionProc.disconnect = connected
        status = connected ? "disconnecting" : "connecting"
        actionProc.running = true
    }

    function connectCountry(code) {
        if (busy) return
        actionProc.disconnect = false
        actionProc.country = code
        status = "connecting"
        actionProc.running = true
    }

    Process {
        id: statusProc
        command: ["protonvpn", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = text.match(/status:\s*(connected|disconnected)/i)
                root.status = m ? m[1].toLowerCase() : "error"
            }
        }
        onExited: (code, status) => {
            if (code !== 0 && root.status === "unknown") root.status = "error"
        }
    }

    Process {
        id: actionProc
        property bool disconnect: false
        property string country: ""
        command: disconnect ? ["protonvpn", "disconnect"]
               : country !== "" ? ["protonvpn", "connect", "--country", country]
               : ["protonvpn", "connect"]
        onExited: (code, status) => {
            actionProc.disconnect = false
            actionProc.country = ""
            if (code !== 0) root.status = "error"
            else root.refresh(true)
        }
    }
}
