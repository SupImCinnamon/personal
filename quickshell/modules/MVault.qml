pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils
import qs.components.bridges

// Password vault state. The work happens in scripts/vault.py (a keepassxc-cli
// wrapper that also types into the focused window through uinput); this
// singleton supervises it and holds everything the views render, so both
// islands mirror. The master password never lives here: it is written to the
// sidecar and the view's field is cleared immediately.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string dbPath: home + "/.local/share/island-vault/vault.kdbx"
    readonly property string scriptPath: Quickshell.shellDir + "/scripts/vault.py"
    readonly property string setupCommand: "python3 " + scriptPath.replace("vault.py", "vault_setup.py")

    readonly property int revealSeconds: 10

    property bool open: false             // panel visible (set by the view)
    property bool ready: false            // sidecar has said hello
    property bool exists: true            // vault file present
    property bool locked: true
    property bool busy: false             // unlock in progress
    property var entries: []
    property string query: ""
    property int selected: 0
    property string errorText: ""
    property string notice: ""
    property var context: ({ appId: "", title: "" })

    // { path, password } while an entry is revealed
    property var revealed: null
    readonly property bool sharing: PortalBridge.activeCasts.length > 0

    readonly property var visibleItems: rank(entries, query, context)
    readonly property var current: visibleItems[selected] ?? null

    onQueryChanged: selected = 0
    onVisibleItemsChanged: if (selected >= visibleItems.length) selected = Math.max(0, visibleItems.length - 1)
    onSharingChanged: if (sharing) revealed = null
    onLockedChanged: {
        revealed = null
        if (locked) { query = ""; selected = 0 }
    }
    onOpenChanged: {
        if (!open) { revealed = null; return }
        errorText = ""
        notice = ""
        query = ""
        selected = 0
        send({ cmd: "touch" })
    }

    // ---- ranking ----------------------------------------------------------

    function words(s) {
        return String(s ?? "").toLowerCase().split(/[^a-z0-9]+/).filter(w => w.length >= 3)
    }

    function host(url) {
        const m = String(url ?? "").match(/^[a-z]+:\/\/([^/:?#]+)/i)
        return m ? m[1].toLowerCase().replace(/^www\./, "") : ""
    }

    // How well an entry matches the window that was focused when the panel opened.
    function contextScore(e, ctx) {
        const hay = (e.title + " " + host(e.url)).toLowerCase()
        let score = 0
        for (const w of words(ctx.appId)) if (hay.includes(w)) score += 2
        for (const w of words(ctx.title)) if (hay.includes(w)) score += 1
        return score
    }

    function rank(list, q, ctx) {
        const needle = q.trim().toLowerCase()
        const out = []
        for (const e of list) {
            const title = e.title.toLowerCase()
            let s = 0
            if (needle) {
                const hay = (e.title + " " + e.username + " " + e.group + " " + host(e.url)).toLowerCase()
                if (!needle.split(/\s+/).every(t => hay.includes(t))) continue
                s = title.startsWith(needle) ? 3 : title.includes(needle) ? 2 : 1
            } else {
                s = contextScore(e, ctx)
            }
            out.push({ entry: e, score: s, suggested: !needle && s > 0 })
        }
        out.sort((a, b) => b.score - a.score || a.entry.title.localeCompare(b.entry.title))
        return out
    }

    // ---- actions ----------------------------------------------------------

    function send(obj) {
        if (sidecar.running) sidecar.write(JSON.stringify(obj) + "\n")
    }

    function captureContext() { send({ cmd: "context" }) }

    function unlock(password) {
        if (!password || busy) return
        errorText = ""
        busy = true
        send({ cmd: "unlock", password: password })
    }

    function lock() { send({ cmd: "lock" }) }

    function move(delta) {
        if (!visibleItems.length) return
        selected = Math.max(0, Math.min(visibleItems.length - 1, selected + delta))
    }

    // mode: login | password | username | totp.  The caller closes the panel so
    // focus returns to the target window before the sidecar starts typing.
    function typeEntry(e, mode, enter) {
        if (!e) return
        send({ cmd: "type", path: e.path, mode: mode, enter: enter === true })
    }

    function copyEntry(e, field) {
        if (!e) return
        notice = ""
        send({ cmd: "copy", path: e.path, field: field })
    }

    function reveal(e) {
        if (!e || sharing) return
        if (revealed && revealed.path === e.path) { revealed = null; return }
        send({ cmd: "reveal", path: e.path })
    }

    function handleEvent(line) {
        let ev
        try { ev = JSON.parse(line) } catch (e) { return }
        switch (ev.event) {
        case "ready":
            ready = true
            exists = ev.exists
            break
        case "state":
            busy = false
            locked = ev.locked
            entries = ev.entries ?? []
            if (ev.locked && ev.reason === "idle") notice = "Locked after inactivity"
            break
        case "context":
            context = { appId: ev.appId ?? "", title: ev.title ?? "" }
            break
        case "revealed":
            if (!sharing) {
                revealed = { path: ev.path, password: ev.password }
                revealTimer.restart()
            }
            break
        case "done":
            if (ev.action === "copy")
                notice = "Copied " + ev.field + " · clears in " + ev.clearAfter + "s"
            break
        case "warning":
            notice = ev.message
            break
        case "error":
            busy = false
            errorText = ev.message
            break
        }
    }

    Timer {
        id: revealTimer
        interval: root.revealSeconds * 1000
        onTriggered: root.revealed = null
    }

    Timer {
        id: restartTimer
        interval: 3000
        onTriggered: sidecar.running = true
    }

    Process {
        id: sidecar
        command: ["python3", "-I", root.scriptPath, "--db", root.dbPath]
        running: true
        stdinEnabled: true
        stdout: SplitParser { onRead: data => root.handleEvent(data) }
        stderr: StdioCollector {}
        onExited: {
            root.ready = false
            root.locked = true
            root.busy = false
            root.entries = []
            restartTimer.restart()
        }
    }
}
