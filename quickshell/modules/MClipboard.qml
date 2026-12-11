pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

// Clipboard history backed by cliphist (wl-paste --watch cliphist store runs
// from the niri startup). Pins are kept separately so they survive a clear.
Singleton {
    id: root

    property bool open: false
    property string query: ""
    property int selected: 0
    property string status: "idle"   // idle | loading | ready | error
    property var items: []           // { id, preview, isImage, mime, path }

    readonly property var pins: store.pins ?? []
    readonly property var seen: store.seen ?? ({})
    readonly property string cacheDir: Quickshell.cachePath("clipboard")
    readonly property string pinsDir: Quickshell.statePath("clipboard-pins")

    readonly property var visibleItems: {
        const q = query.trim().toLowerCase()
        const pinned = {}
        for (const p of pins) if (p.sourceId) pinned[String(p.sourceId)] = true

        const out = []
        for (const p of pins) {
            if (q) {
                const hay = ((p.preview ?? "") + " " + (p.text ?? "")).toLowerCase()
                if (!hay.includes(q)) continue
            }
            out.push({ kind: "pin", section: "PINNED", pin: p })
        }
        for (const it of items) {
            if (pinned[String(it.id)]) continue
            if (q && !((it.preview ?? "").toLowerCase().includes(q))) continue
            out.push({ kind: "history", section: "HISTORY", item: it })
        }
        return out
    }

    onOpenChanged: {
        if (!open) return
        query = ""
        selected = 0
        refresh()
        trackNow()
    }
    onQueryChanged: selected = 0
    onVisibleItemsChanged: {
        if (selected >= visibleItems.length)
            selected = Math.max(0, visibleItems.length - 1)
        maybeDecodeSelected()
    }
    onSelectedChanged: maybeDecodeSelected()

    function move(delta) {
        if (!visibleItems.length) return
        selected = Math.max(0, Math.min(visibleItems.length - 1, selected + delta))
    }

    function copyIndex(i) {
        const e = visibleItems[i]
        if (e) copy(e)
    }

    function copy(e) {
        if (e.kind === "pin") {
            const p = e.pin
            if (p.kind === "image")
                Quickshell.execDetached(["bash", "-c",
                    'wl-copy --type "$1" < "$2"', "bash", p.mime || "image/png", p.path])
            else
                Quickshell.clipboardText = p.text ?? ""
            return
        }

        const it = e.item
        if (it.isImage)
            Quickshell.execDetached(["bash", "-c",
                'cliphist decode "$1" | wl-copy --type "$2"', "bash",
                String(it.id), it.mime || "image/png"])
        else
            Quickshell.execDetached(["bash", "-c",
                'cliphist decode "$1" | wl-copy', "bash", String(it.id)])
    }

    function togglePin(e) {
        if (e.kind === "pin") unpin(e.pin)
        else pin(e.item)
    }

    function pinKey() {
        return Date.now().toString(36) + Math.random().toString(36).slice(2, 6)
    }

    function addPin(p) {
        store.pins = [p].concat(root.pins.filter(x => x.key !== p.key))
        selected = 0
    }

    function unpin(p) {
        store.pins = root.pins.filter(x => x.key !== p.key)
        if (p.kind === "image" && p.path)
            Quickshell.execDetached(["rm", "-f", p.path])
    }

    function deleteHistoryItem(it) {
        Quickshell.execDetached(["bash", "-c",
            'printf "%s\n" "$1" | cliphist delete', "bash", String(it.id)])
        if (it.path) Quickshell.execDetached(["rm", "-f", it.path])
        items = items.filter(x => String(x.id) !== String(it.id))

        const s = Object.assign({}, store.seen || {})
        delete s[String(it.id)]
        store.seen = s
    }

    function deleteEntry(e) {
        if (!e) return
        if (e.kind === "pin") {
            const pin = e.pin
            const src = items.find(x => String(x.id) === String(pin.sourceId))
            unpin(pin)
            if (src) deleteHistoryItem(src)
            return
        }
        deleteHistoryItem(e.item)
    }

    property var textPinItem: null

    function pin(it) {
        if (!it) return
        if (pins.some(p => String(p.sourceId) === String(it.id)))
            return
        if (it.isImage) pinImage(it)
        else {
            if (textPinProc.running) return
            textPinItem = it
            textPinProc.running = true
        }
    }

    function pinImage(it) {
        if (imagePinProc.running) return
        const ext = (it.path && it.path.includes(".")) ? it.path.split(".").pop()
                  : ((it.mime || "image/png").split("/")[1] || "png").replace("jpeg", "jpg")
        const key = pinKey()
        const dest = root.pinsDir + "/" + key + "." + ext
        imagePinProc.item = it
        imagePinProc.key = key
        imagePinProc.path = dest
        imagePinProc.running = true
    }

    // ---- timestamps ------------------------------------------------------
    // cliphist has no per-entry time. Vicinae's DB was used once to seed the
    // historical entries; from then on new IDs are timestamped here.
    function sourceTime(e) {
        if (!e) return 0
        const map = store.seen || {}
        if (e.kind === "pin") return map[String(e.pin.sourceId)] || 0
        return map[String(e.item.id)] || 0
    }

    function entryTime(e) {
        if (!e) return 0
        if (e.kind === "pin") return sourceTime(e) || e.pin.addedAt || 0
        return sourceTime(e)
    }

    function timeLabel(ms) {
        if (!ms) return ""
        const d = new Date(ms)
        const now = new Date()
        if (d.toDateString() === now.toDateString())
            return Qt.formatDateTime(d, "HH:mm")
        const yesterday = new Date(now.getTime())
        yesterday.setDate(yesterday.getDate() - 1)
        if (d.toDateString() === yesterday.toDateString()) return "Yesterday"
        return Qt.formatDate(d, "d MMM")
    }

    function trackNow() {
        if (trackProc.running) return
        trackProc.running = true
    }

    function trackIds(text) {
        const ids = text.split("\n").map(s => s.trim()).filter(s => s !== "")
        const existing = store.seen || {}
        const initialized = store.seenInitialized === true
        const now = Date.now()
        const next = {}
        let changed = false

        for (const id of ids) {
            const prev = existing[id]
            if (prev === undefined) {
                next[id] = initialized ? now : 0
                changed = true
            } else {
                next[id] = prev
            }
        }
        if (changed || Object.keys(existing).length !== ids.length)
            store.seen = next
        if (!initialized)
            store.seenInitialized = true
    }

    // ---- image decoding --------------------------------------------------
    function ensureImage(item) {
        if (!item || !item.isImage || item.path) return
        if (imageDecodeProc.running) {
            imageDecodeProc.pending = String(item.id)
            return
        }
        imageDecodeProc.targetId = String(item.id)
        imageDecodeProc.running = true
    }

    function maybeDecodeSelected() {
        const e = visibleItems[selected]
        if (!e) return
        const d = e.kind === "pin" ? e.pin : e.item
        const img = e.kind === "pin" ? e.pin.kind === "image" : e.item.isImage
        if (img && !d.path && e.kind === "history") ensureImage(e.item)
    }

    function updateImage(id, mime, path) {
        const i = items.findIndex(x => String(x.id) === String(id))
        if (i < 0 || !path) return
        const next = items.slice()
        next[i] = Object.assign({}, next[i], { mime: mime, path: path })
        items = next
    }

    function clearHistory() {
        Quickshell.execDetached(["bash", "-c",
            'cliphist wipe; rm -rf "$1"', "bash", root.cacheDir])
        items = []
        store.seen = ({})
        store.seenInitialized = true
        status = "ready"
        selected = 0
    }

    function refresh() {
        if (listProc.running) return
        status = "loading"
        listProc.running = true
    }

    function parseList(text) {
        const out = []
        for (const line of text.split("\n")) {
            if (!line) continue
            const f = line.split("\u001f")
            if (f.length < 4) continue
            const preview = f[1]
            const mime = f[2].trim()
            const path = f[3].trim()
            out.push({
                id: f[0],
                preview: preview,
                isImage: preview.includes("binary data") || mime.startsWith("image/"),
                mime: mime,
                path: path
            })
        }
        items = out
        status = "ready"
    }

    readonly property string listScript: [
        'cache="$1"',
        'mkdir -p "$cache"',
        'n=0',
        'cliphist list | while IFS=$\'\\t\' read -r id preview; do',
        '  n=$((n+1))',
        '  mime=""',
        '  path=""',
        '  case "$preview" in',
        '    *"binary data"*)',
        '      if [ "$n" -le 120 ]; then',
        '        existing=$(ls "$cache/$id".* 2>/dev/null | head -n 1)',
        '        if [ -n "$existing" ]; then',
        '          path="$existing"',
        '        else',
        '          base="$cache/$id"',
        '          cliphist decode "$id" > "$base" 2>/dev/null',
        '          mime=$(file -b --mime-type "$base" 2>/dev/null)',
        '          ext=${mime#*/}; ext=${ext%%+*}; [ "$ext" = "jpeg" ] && ext=jpg; [ "$ext" = "svg+xml" ] && ext=svg; [ -z "$ext" ] && ext=img',
        '          path="$base.$ext"',
        '          mv -f "$base" "$path" 2>/dev/null || cp -f "$base" "$path" 2>/dev/null',
        '        fi',
        '        mime=$(file -b --mime-type "$path" 2>/dev/null)',
        '      fi',
        '      ;;',
        '  esac',
        '  printf \'%s\\x1f%s\\x1f%s\\x1f%s\\n\' "$id" "$preview" "$mime" "$path"',
        'done',
        'ls -t "$cache" 2>/dev/null | tail -n +201 | while IFS= read -r f; do rm -f -- "$cache/$f"; done',
    ].join("\n")

    readonly property string decodeScript: [
        'cache="$1"; id="$2"',
        'mkdir -p "$cache"',
        'existing=$(ls "$cache/$id".* 2>/dev/null | head -n 1)',
        'if [ -n "$existing" ]; then',
        '  mime=$(file -b --mime-type "$existing" 2>/dev/null)',
        '  printf \'%s\\x1f%s\\n\' "$mime" "$existing"',
        '  exit 0',
        'fi',
        'base="$cache/$id"',
        'cliphist decode "$id" > "$base" 2>/dev/null',
        'mime=$(file -b --mime-type "$base" 2>/dev/null)',
        'ext=${mime#*/}; ext=${ext%%+*}; [ "$ext" = "jpeg" ] && ext=jpg; [ "$ext" = "svg+xml" ] && ext=svg; [ -z "$ext" ] && ext=img',
        'path="$base.$ext"',
        'mv -f "$base" "$path" 2>/dev/null || cp -f "$base" "$path" 2>/dev/null',
        'printf \'%s\\x1f%s\\n\' "$mime" "$path"',
    ].join("\n")

    Process {
        id: listProc
        command: ["bash", "-c", root.listScript, "bash", root.cacheDir]
        stdout: StdioCollector { onStreamFinished: root.parseList(text) }
        stderr: StdioCollector {}
        onExited: (code, status) => {
            if (code !== 0 && root.status === "loading") root.status = "error"
        }
    }

    Process {
        id: trackProc
        command: ["bash", "-c", "cliphist list | head -n 1000 | cut -f1"]
        stdout: StdioCollector { onStreamFinished: root.trackIds(text) }
        stderr: StdioCollector {}
    }

    Timer {
        interval: 10000
        repeat: true
        running: true
        onTriggered: root.trackNow()
    }

    Process {
        id: imageDecodeProc
        property string targetId: ""
        property string pending: ""
        command: ["bash", "-c", root.decodeScript, "bash", root.cacheDir, imageDecodeProc.targetId]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.split("\u001f")
                if (f.length >= 2)
                    root.updateImage(imageDecodeProc.targetId, (f[0] ?? "").trim(), (f[1] ?? "").trim())
                if (imageDecodeProc.pending !== "") {
                    const next = imageDecodeProc.pending
                    imageDecodeProc.pending = ""
                    imageDecodeProc.targetId = next
                    imageDecodeProc.running = true
                }
            }
        }
    }

    Process {
        id: textPinProc
        command: ["cliphist", "decode", String(root.textPinItem?.id ?? "")]
        stdout: StdioCollector {
            onStreamFinished: {
                const it = root.textPinItem
                root.textPinItem = null
                if (!it || text.trim() === "") return
                root.addPin({
                    key: root.pinKey(),
                    kind: "text",
                    text: text,
                    preview: it.preview,
                    sourceId: it.id,
                    addedAt: Date.now()
                })
            }
        }
    }

    Process {
        id: imagePinProc
        property var item: null
        property string key: ""
        property string path: ""
        command: ["bash", "-c",
            'mkdir -p "$1"; if [ -s "$2" ]; then cp -f "$2" "$3"; else cliphist decode "$4" > "$3"; fi',
            "bash", root.pinsDir, imagePinProc.item?.path ?? "",
            imagePinProc.path, String(imagePinProc.item?.id ?? "")]
        onExited: (code, status) => {
            if (code === 0 && imagePinProc.item) {
                root.addPin({
                    key: imagePinProc.key,
                    kind: "image",
                    path: imagePinProc.path,
                    mime: imagePinProc.item.mime || "image/png",
                    preview: imagePinProc.item.preview,
                    sourceId: imagePinProc.item.id,
                    addedAt: Date.now()
                })
            }
            imagePinProc.item = null
        }
    }

    Process {
        running: true
        command: ["mkdir", "-p", root.pinsDir, root.cacheDir]
    }

    Component.onCompleted: trackNow()

    FileView {
        path: Quickshell.statePath("clipboard.json")
        printErrors: false
        onAdapterUpdated: writeAdapter()

        JsonAdapter {
            id: store
            property var pins: []
            property var seen: ({})
            property bool seenInitialized: false
        }
    }
}
