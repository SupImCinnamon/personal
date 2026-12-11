pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

// App launcher state: search query, ranked results, calculator and the actions
// they trigger. Lives here (not in the view) so both islands mirror each other,
// like MFileChooser / MScreencast.
//
// Results are a flat list of { kind, section, ... } items:
//   app    { app }        an installed application
//   window { window }     an open niri window
//   calc   { expression, value }
//   web    { text }       search fallback
Singleton {
    id: root

    property bool open: false
    property string query: ""
    property int selected: 0

    // Open windows, most recently focused first. Refreshed while the launcher is open.
    property var windows: []

    // ---- apps -------------------------------------------------------------
    readonly property var apps: {
        const values = DesktopEntries.applications.values   // re-run once entries load
        const list = []
        for (let i = 0; i < values.length; i++) {
            const e = values[i]
            if (!e || e.noDisplay) continue
            list.push({
                entry: e,
                id: e.id,
                name: e.name || e.id,
                detail: e.comment || e.genericName || "",
                icon: e.icon || "",
                keywords: String(e.keywords ?? ""),
                categories: String(e.categories ?? ""),
                count: (store.counts || {})[e.id] || 0
            })
        }
        return list
    }

    // ---- results ----------------------------------------------------------
    readonly property var results: buildResults()

    function buildResults() {
        const q = query.trim().toLowerCase()
        const out = []

        if (q === "") {
            const list = apps.slice().sort((a, b) => b.count - a.count || a.name.localeCompare(b.name))
            for (const app of list) out.push({ kind: "app", section: "APPS", app: app })
            return out
        }

        const calc = calcValue(q)
        if (calc !== null)
            out.push({ kind: "calc", section: "CALCULATOR", expression: query.trim(), value: calc })

        const matches = []
        for (const app of apps) {
            const score = scoreApp(app, q)
            if (score >= 0) matches.push({ app: app, score: score })
        }
        matches.sort((a, b) => a.score - b.score || b.app.count - a.app.count
                                || a.app.name.localeCompare(b.app.name))
        for (const m of matches.slice(0, 6))
            out.push({ kind: "app", section: "APPLICATIONS", app: m.app })

        const winMatches = []
        for (const w of windows) {
            const score = scoreWindow(w, q)
            if (score >= 0) winMatches.push({ window: w, score: score })
        }
        winMatches.sort((a, b) => a.score - b.score || b.window.stamp - a.window.stamp)
        for (const m of winMatches.slice(0, 5))
            out.push({ kind: "window", section: "OPEN WINDOWS", window: m.window })

        if (calc === null)
            out.push({ kind: "web", section: "WEB", text: query.trim() })

        return out
    }

    function scoreApp(app, q) {
        const name = app.name.toLowerCase()
        if (name === q) return 0
        if (name.startsWith(q)) return 1
        if (app.id.toLowerCase().startsWith(q)) return 2
        const words = name.split(/[\s\-_.]+/)
        if (words.some(w => w.startsWith(q))) return 3
        if (name.includes(q)) return 4
        if (app.detail.toLowerCase().includes(q)
                || app.keywords.toLowerCase().includes(q)
                || app.categories.toLowerCase().includes(q)) return 5
        return -1
    }

    function scoreWindow(w, q) {
        const title = w.title.toLowerCase()
        const app = w.appName.toLowerCase()
        if (title === q || app === q) return 0
        if (title.startsWith(q)) return 1
        if (app.startsWith(q)) return 2
        const words = title.split(/[\s\-_.—|]+/)
        if (words.some(x => x.startsWith(q))) return 3
        if (title.includes(q) || app.includes(q)) return 4
        return -1
    }

    onQueryChanged: selected = 0
    onResultsChanged: if (selected >= results.length) selected = Math.max(0, results.length - 1)

    // ---- navigation & actions --------------------------------------------
    function move(delta) {
        if (results.length === 0) return
        selected = Math.max(0, Math.min(results.length - 1, selected + delta))
    }

    function choose(index) {
        const r = results[index]
        if (!r) return
        switch (r.kind) {
        case "app": launch(r.app); break
        case "window": focusWindow(r.window); break
        case "calc": Quickshell.clipboardText = formatNumber(r.value); break
        case "web": searchWeb(r.text); break
        }
    }

    function launch(app) {
        recordUse(app.id)
        app.entry.execute()
    }

    function focusWindow(w) {
        Quickshell.execDetached(["niri", "msg", "action", "focus-window", "--id", String(w.id)])
    }

    function searchWeb(text) {
        Quickshell.execDetached(["xdg-open", "https://duckduckgo.com/?q=" + encodeURIComponent(text)])
    }

    // ---- calculator -------------------------------------------------------
    // Only expressions built from digits, operators and parentheses are treated
    // as maths; nothing is evaluated with eval().
    function calcValue(expr) {
        const s = expr.replace(/\s+/g, "")
        if (/^\d{4}-\d{1,2}-\d{1,2}$/.test(s)) return null   // dates, not maths
        if (!/[0-9]/.test(s) || !/[+\-*\/%^()]/.test(s)) return null
        if (!/^[0-9.+\-*\/%^()]+$/.test(s)) return null
        try {
            const v = evaluate(s)
            if (!isFinite(v)) return null
            return Math.round(v * 1e6) / 1e6
        } catch (e) {
            return null
        }
    }

    // Recursive descent: + -  * / %  unary -  ^ (right associative)
    function evaluate(s) {
        let i = 0
        const peek = () => s[i] ?? ""
        const digits = c => c >= "0" && c <= "9"

        function atom() {
            if (peek() === "(") {
                i++
                const v = expression()
                if (peek() !== ")") throw new Error("unbalanced")
                i++
                return v
            }
            const start = i
            while (digits(peek()) || peek() === ".") i++
            if (start === i) throw new Error("expected number")
            const n = parseFloat(s.slice(start, i))
            if (isNaN(n)) throw new Error("bad number")
            return n
        }

        function power() {
            const base = atom()
            if (peek() === "^") {
                i++
                return Math.pow(base, unary())
            }
            return base
        }

        function unary() {
            if (peek() === "-") { i++; return -unary() }
            if (peek() === "+") { i++; return unary() }
            return power()
        }

        function term() {
            let v = unary()
            while (peek() === "*" || peek() === "/" || peek() === "%") {
                const op = s[i++]
                const r = unary()
                v = op === "*" ? v * r : op === "/" ? v / r : v % r
            }
            return v
        }

        function expression() {
            let v = term()
            while (peek() === "+" || peek() === "-") {
                const op = s[i++]
                const r = term()
                v = op === "+" ? v + r : v - r
            }
            return v
        }

        const v = expression()
        if (i !== s.length) throw new Error("trailing input")
        return v
    }

    function formatNumber(v) {
        if (Object.is(v, -0)) v = 0
        return String(v)
    }

    // ---- open windows (niri) ---------------------------------------------
    function refreshWindows() {
        if (winProc.running) return
        winProc.running = true
    }

    function setWindows(output) {
        const lines = output.trim().split("\n").map(l => l.trim()).filter(l => l !== "")
        let wins = []
        let spaces = []
        try { wins = JSON.parse(lines[0] || "[]") } catch (e) {}
        try { spaces = JSON.parse(lines[1] || "[]") } catch (e) {}
        if (!Array.isArray(wins)) wins = []
        if (!Array.isArray(spaces)) spaces = []

        const spaceById = {}
        for (const s of spaces) spaceById[s.id] = s

        const list = []
        for (const w of wins) {
            const app = Util.appInfo(w.app_id || "")
            const space = spaceById[w.workspace_id]
            list.push({
                id: w.id,
                title: w.title || app.name,
                appId: w.app_id || "",
                appName: app.name,
                icon: app.icon,
                workspace: space ? space.idx : 0,
                output: space ? space.output : "",
                focused: !!w.is_focused,
                stamp: w.focus_timestamp?.nanos ? w.focus_timestamp.secs + w.focus_timestamp.nanos / 1e9
                                                : (w.focus_timestamp?.secs ?? 0)
            })
        }
        list.sort((a, b) => (b.focused ? 1 : 0) - (a.focused ? 1 : 0) || b.stamp - a.stamp)
        windows = list
    }

    Process {
        id: winProc
        command: ["sh", "-c",
            "niri msg --json windows 2>/dev/null; echo; niri msg --json workspaces 2>/dev/null"]
        stdout: StdioCollector { onStreamFinished: root.setWindows(text) }
    }

    Timer {
        interval: 2000
        repeat: true
        running: root.open
        onTriggered: root.refreshWindows()
    }

    onOpenChanged: {
        if (!open) return
        query = ""
        selected = 0
        refreshWindows()
    }

    // ---- usage ------------------------------------------------------------
    function recordUse(id) {
        if (!id) return
        const next = Object.assign({}, store.counts || {})
        next[id] = (next[id] || 0) + 1
        store.counts = next
    }

    FileView {
        path: Quickshell.statePath("applauncher.json")
        printErrors: false
        onAdapterUpdated: writeAdapter()

        JsonAdapter {
            id: store
            property var counts: ({})
        }
    }
}
