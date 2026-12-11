pragma Singleton
import QtQuick
import Quickshell
import qs.utils
import qs.components.bridges

// Screen share picker state. Lives here so both islands show the same
// tab and selection.
Singleton {
    id: root

    // ---- the request (see island_portal.py, ScreenCast.Start) ----------------
    // { app_id, types (1 monitor | 2 window), outputs: [name], windows: [...], focused_output }
    property var req: null
    readonly property bool allowScreens: ((req?.types ?? 1) & 1) !== 0
    readonly property bool allowWindows: ((req?.types ?? 0) & 2) !== 0
    readonly property var outputs: req?.outputs ?? []
    // [{ id, app_id, title, workspace, output, focused }], most recently used first
    readonly property var windows: req?.windows ?? []
    readonly property var app: Util.appInfo(req?.app_id ?? "")

    // ---- picker state -------------------------------------------------------------
    property string tab: "screens"     // "screens" | "windows"
    property var selected: null        // { kind: "monitor"|"window", id }
    property string query: ""          // window filter

    readonly property var filteredWindows: filterWindows(query)

    function filterWindows(text) {
        const q = text.trim().toLowerCase()
        if (!q) return windows
        return windows.filter(w => (w.title + " " + w.app_id + " " + Util.appInfo(w.app_id).name).toLowerCase().includes(q))
    }

    // Screens in their real left-to-right order.
    readonly property var screens: Quickshell.screens
        .filter(s => outputs.includes(s.name))
        .sort((a, b) => a.x - b.x || a.y - b.y)

    function isSelected(kind, id) {
        return selected !== null && selected.kind === kind && selected.id === id
    }

    function select(kind, id) {
        selected = { kind: kind, id: id }
    }

    function windowById(id) {
        return windows.find(w => w.id === id) ?? null
    }

    // Short description for the footer and the sharing pill.
    readonly property string summary: {
        if (!selected) return ""
        if (selected.kind === "monitor") return selected.id
        const w = windowById(selected.id)
        return w ? (w.title || Util.appInfo(w.app_id).name) : ""
    }

    // Switching tabs selects something sensible in the new tab.
    function setTab(t) {
        if (t === "screens" && !allowScreens) return
        if (t === "windows" && !allowWindows) return
        tab = t
        if (t === "screens" && selected?.kind !== "monitor")
            selected = outputs.length ? { kind: "monitor", id: req?.focused_output ?? outputs[0] } : null
        if (t === "windows" && selected?.kind !== "window")
            selected = filteredWindows.length ? { kind: "window", id: filteredWindows[0].id } : null
    }

    // Arrow keys: move through screens (left/right) or windows (up/down).
    function step(delta) {
        const ids = tab === "screens" ? screens.map(s => s.name) : filteredWindows.map(w => w.id)
        if (!ids.length) return
        const kind = tab === "screens" ? "monitor" : "window"
        const i = selected?.kind === kind ? ids.indexOf(selected.id) : -1
        select(kind, ids[Math.max(0, Math.min(ids.length - 1, i + delta))])
    }

    function share() {
        if (selected) PortalBridge.acceptSource(selected.kind, selected.id)
    }

    function begin(r) {
        req = r
        query = ""
        const screensOk = (r.types & 1) !== 0
        const windowsOk = (r.types & 2) !== 0 && (r.windows ?? []).length > 0
        tab = screensOk || !windowsOk ? "screens" : "windows"
        selected = tab === "screens"
            ? ((r.outputs ?? []).length ? { kind: "monitor", id: r.focused_output ?? r.outputs[0] } : null)
            : { kind: "window", id: r.windows[0].id }
    }

    // Keep a visible window selected while filtering. Filters `query` itself:
    // filteredWindows may not have updated yet when this runs.
    onQueryChanged: {
        const shown = filterWindows(query)
        if (tab === "windows" && shown.length && !shown.some(w => isSelected("window", w.id)))
            select("window", shown[0].id)
    }

    Connections {
        target: PortalBridge
        function onRequestChanged() {
            const r = PortalBridge.request
            if (r && r.type === "screencast") root.begin(r)
        }
    }
}
