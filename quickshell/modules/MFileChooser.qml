pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils
import qs.components.bridges

// File chooser state. Lives here (not in the view) so both islands mirror
// each other: navigating, searching or picking on one screen shows on the other.
//
// Paths are plain strings ("/home/me/x"); `folder` and picked entries are
// file:// URLs, always built with toUrl() so they compare equal.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")

    // Files dropped here show up under "Warehouse" in the chooser.
    readonly property string warehouse: home + "/.config/quickshell/warehouse"

    // ---- the current request (see island_portal.py) -------------------------
    property var req: null

    // A pick started from inside the shell (currently the profile picture).
    // It reuses this view but returns to a callback instead of the portal.
    property bool local: false
    property var localCallback: null

    readonly property bool isSave: req?.type === "save"
    readonly property bool dirMode: req?.directory === true
    readonly property bool multiple: req?.multiple === true

    readonly property string appId: req?.app_id ?? ""
    readonly property var appEntry: {
        DesktopEntries.applications.values   // re-run once desktop entries are loaded
        return appId ? (DesktopEntries.byId(appId) ?? DesktopEntries.heuristicLookup(appId)) : null
    }
    readonly property string appName: appEntry?.name
        || (local ? "Profile picture" : appId ? Util.capitalize(appId.split(".").pop()) : "An app")
    readonly property string appIcon: local
        ? Quickshell.iconPath("image-x-generic", "application-x-executable")
        : Quickshell.iconPath(appEntry?.icon ?? "", "application-x-executable")
    readonly property string acceptLabel: (req?.accept_label ?? "").replace(/_/g, "")
        || (isSave ? "Save" : dirMode ? "Select" : "Open")

    // The folder the app last worked in: the one it asked for, or the one we
    // last picked from for it. Empty if neither is known.
    readonly property string appFolder: req?.current_folder || (appId ? (store.appFolders[appId] ?? "") : "")
    // Where "continue where ... left off" points.
    readonly property string resumeFolder: appFolder || store.lastPath || home

    // ---- navigation & selection ---------------------------------------------
    property string page: "suggestions"   // "suggestions" | "browse"
    property string folder: toUrl(home)   // folder shown in the browser
    readonly property string folderPath: toPath(folder)
    property var picked: []               // selected file:// URLs (open dialogs)
    property string fileName: ""          // save dialogs
    property bool askOverwrite: false
    property bool pickedListOpen: false   // the "+N" list in the footer

    function navigate(path) {
        folder = toUrl(norm(path))
        page = "browse"
    }

    // Open a folder from a click. In path mode the box follows along.
    function open(path) {
        navigate(path)
        if (pathMode) query = tildify(norm(path)).replace(/\/?$/, "/")
        else query = ""
    }

    function togglePick(url) {
        picked = picked.includes(url) ? picked.filter(x => x !== url) : picked.concat([url])
    }

    // ---- lens (the app's file filter) -----------------------------------------
    // Portal filters: [[label, [[0, glob] | [1, mime], ...]], ...]
    readonly property var filters: req?.filters ?? []
    property int filterIndex: 0
    property bool lensOn: true
    readonly property var lens: filters[filterIndex] ?? null
    readonly property bool lensActive: lensOn && lens !== null && !dirMode
    readonly property var lensRules: (lens?.[1] ?? []).map(([kind, pattern]) =>
        kind === 0 ? { re: globToRegex(pattern) } : { mime: pattern.toLowerCase() })

    // The filter's name, without the pattern list some apps put in it
    // ("Images (*.png, *.jpg)" -> "Images"). Falls back to "Allowed".
    readonly property string lensName: {
        const label = String(lens?.[0] ?? "").replace(/\s*[(\[].*$/, "").trim()
        return label && !/[*;]/.test(label) ? label : "Allowed"
    }

    // Short, deduplicated tags for the filter: [".png", ".jpg", "Images", ...]
    readonly property var lensTokens: {
        const out = []
        for (const [kind, pattern] of lens?.[1] ?? []) {
            const t = kind === 0 ? globLabel(pattern) : mimeLabel(pattern)
            if (!out.some(x => x.toLowerCase() === t.toLowerCase())) out.push(t)
        }
        return out
    }

    // "*.[pP][nN][gG]" (Electron's case-insensitive style) -> ".png"
    function globLabel(glob) {
        const g = glob.replace(/\[(.)(.)\]/g, (m, a, b) => a.toLowerCase() === b.toLowerCase() ? a.toLowerCase() : m)
        if (g === "*" || g === "*.*") return "Any file"
        const ext = g.match(/^\*(\.[^*?\[\]]+)$/)
        return ext ? ext[1].toLowerCase() : g
    }

    // "image/*" -> "Images", "image/jpeg" -> ".jpg", unknown -> its subtype
    function mimeLabel(mime) {
        const m = mime.toLowerCase()
        const groups = { "image/*": "Images", "video/*": "Videos", "audio/*": "Audio", "text/*": "Text", "*/*": "Any file" }
        if (groups[m]) return groups[m]
        const ext = mimeDb.extOf[mimeDb.aliases[m] ?? m]
        if (ext) return "." + ext
        return (m.split("/")[1] ?? m).split("+")[0].replace(/^(x-|vnd\.)/, "")
    }

    // Whether a file can be picked under the current lens. Folders always can.
    function accepts(name, isDir) {
        if (isDir || !lensActive) return true
        let mime = null
        for (const rule of lensRules) {
            if (rule.re) {
                if (rule.re.test(name)) return true
            } else {
                if (mime === null) mime = mimeOf(name)
                if (isA(mime, rule.mime)) return true
            }
        }
        return false
    }

    // ---- search box ------------------------------------------------------------
    // Text starting with / or ~ is a path: the browser goes to that folder and
    // only shows names starting with what follows the last slash.
    // Anything else searches the home folder.
    property string query: ""
    readonly property bool pathMode: /^[\/~]/.test(query)
    readonly property bool searchMode: query.trim() !== "" && !pathMode
    readonly property string pathDir: pathMode ? norm(expand(query).replace(/[^\/]*$/, "")) : ""
    readonly property string pathPrefix: pathMode ? expand(query).replace(/^.*\//, "") : ""
    property bool pathMissing: false

    property var results: []   // [{ name, path, isDir, modified, size }]
    readonly property bool searching: searchDelay.running || searchProc.running

    // Works from `query` directly: the derived properties above may not have
    // updated yet when this runs.
    onQueryChanged: {
        if (/^[\/~]/.test(query)) {
            const dir = norm(expand(query).replace(/[^\/]*$/, ""))
            page = "browse"
            if (dir === folderPath) pathMissing = false
            else checkDir.check(dir)
        } else if (query.trim() !== "") {
            searchDelay.restart()
        } else {
            searchDelay.stop()
            results = []
            pathMissing = false
        }
    }

    Timer {
        id: searchDelay
        interval: 200
        onTriggered: searchProc.search(root.query.trim())
    }

    Process {
        id: searchProc
        property string pending: ""

        function search(q) {
            if (running) { pending = q; running = false; return }
            command = ["sh", "-c",
                'fd --ignore-case --fixed-strings --absolute-path --print0 '
                + (root.dirMode ? "--type d " : "")
                + '-- "$1" "$2" | head -z -n 2000 | xargs -0 -r stat -L -c "%F|%Y|%s|%n" 2>/dev/null',
                "sh", q, root.home]
            running = true
        }

        onRunningChanged: if (!running && pending !== "") {
            const q = pending
            pending = ""
            search(q)
        }

        stdout: StdioCollector {
            onStreamFinished: {
                if (searchProc.pending !== "" || !root.searchMode) return
                const q = root.query.trim().toLowerCase()
                const found = []
                for (const line of text.split("\n")) {
                    const parts = line.split("|")
                    if (parts.length < 4) continue
                    const path = root.norm(parts.slice(3).join("|"))   // fd adds a trailing / to folders
                    found.push({
                        name: path.replace(/^.*\//, ""),
                        path: path,
                        isDir: parts[0] === "directory",
                        modified: new Date(Number(parts[1]) * 1000),
                        size: Number(parts[2])
                    })
                }
                // exact name, then prefix, then anywhere; shallower paths first
                const score = r => {
                    const n = r.name.toLowerCase()
                    return (n === q ? 0 : n.startsWith(q) ? 1 : 2) * 1000 + r.path.split("/").length
                }
                found.sort((a, b) => score(a) - score(b))
                root.results = found.slice(0, 150)
            }
        }
    }

    // Checks that a typed folder exists before going there.
    Process {
        id: checkDir
        property string target: ""
        property string pending: ""

        function check(dir) {
            if (running) { pending = dir; return }
            target = dir
            command = ["test", "-d", dir]
            running = true
        }

        onExited: code => {
            if (pending !== "") {
                const next = pending
                pending = ""
                check(next)
                return
            }
            if (target !== root.norm(root.expand(root.query).replace(/[^\/]*$/, ""))) return
            root.pathMissing = code !== 0
            if (code === 0) root.navigate(target)
        }
    }

    // ---- request lifecycle -------------------------------------------------------
    function begin(r) {
        req = r
        query = ""
        results = []
        pathMissing = false
        picked = []
        askOverwrite = false
        pickedListOpen = false
        lensOn = true

        const wanted = r.current_filter?.[0]
        const idx = wanted ? filters.findIndex(f => f[0] === wanted) : -1
        filterIndex = Math.max(0, idx)

        let start = resumeFolder
        let name = r.current_name || ""
        if (r.current_file) {
            start = dirname(r.current_file)
            name = r.current_file.replace(/^.*\//, "")
        }
        folder = toUrl(norm(start))
        fileName = name
        // Saving: show where it goes. Opening: start on suggestions.
        page = isSave ? "browse" : "suggestions"
    }

    // Called with the chosen URLs. Remembers the folder for next time.
    function finish(urls) {
        if (local) {
            const cb = localCallback
            local = false
            localCallback = null
            req = null
            if (cb && urls.length) cb(urls)
            return
        }
        if (urls.length) {
            const first = toPath(urls[0])
            remember(dirMode ? first : dirname(first))
        }
        PortalBridge.accept(urls)
    }

    // A local pick (or the portal chooser when one is open).
    function cancel() {
        if (local) {
            local = false
            localCallback = null
            req = null
            return
        }
        PortalBridge.cancel()
    }

    // Open the picker from inside the shell. Restricts it to images.
    function pickFile(callback) {
        local = true
        localCallback = callback
        begin({
            type: "open",
            app_id: "",
            multiple: false,
            directory: false,
            accept_label: "Use image",
            filters: [["Images", [[0, "*.png"], [0, "*.jpg"], [0, "*.jpeg"], [0, "*.webp"], [0, "*.gif"]]]]
        })
    }

    function remember(path) {
        store.lastPath = path
        if (appId) store.appFolders = Object.assign({}, store.appFolders, { [appId]: path })
    }

    Connections {
        target: PortalBridge
        function onRequestChanged() {
            const r = PortalBridge.request
            if (r && r.type !== "screencast") root.begin(r)
        }
    }

    // ---- remembered folders (survive restarts) -----------------------------------
    // FolderListModel lists the parent folder when the folder is missing, so make sure the warehouse exists.
    Process {
        running: true
        command: ["mkdir", "-p", root.warehouse, Quickshell.stateDir]
    }

    FileView {
        path: Quickshell.statePath("filechooser.json")
        printErrors: false
        onAdapterUpdated: writeAdapter()

        JsonAdapter {
            id: store
            property string lastPath: ""
            property var appFolders: ({})   // app id -> folder
        }
    }

    // ---- paths ------------------------------------------------------------------
    function toUrl(path) { return "file://" + path.split("/").map(encodeURIComponent).join("/") }
    function toPath(url) { return decodeURIComponent(String(url).replace(/^file:\/\//, "")) }
    function norm(path) { return path.length > 1 ? path.replace(/\/+$/, "") : path }
    function dirname(path) { return path.replace(/\/[^\/]*$/, "") || "/" }
    function expand(path) { return path.startsWith("~") ? home + path.slice(1) : path }
    function tildify(path) { return path === home || path.startsWith(home + "/") ? "~" + path.slice(home.length) : path }

    // ---- mime types (shared-mime-info, matched by file name only) -----------------
    FileView { id: globsFile; path: "/usr/share/mime/globs2"; blockLoading: true }
    FileView { id: subclassFile; path: "/usr/share/mime/subclasses"; blockLoading: true }
    FileView { id: aliasFile; path: "/usr/share/mime/aliases"; blockLoading: true }

    readonly property var mimeDb: {
        const db = { exts: {}, extOf: {}, names: {}, others: [], parents: {}, aliases: {} }
        // globs2 is sorted by weight, so the first match for a glob wins
        for (const line of globsFile.text().split("\n")) {
            if (!line || line.startsWith("#")) continue
            const [, mime, glob] = line.split(":")
            if (!glob || glob === "__NOGLOBS__") continue
            const g = glob.toLowerCase()
            if (/^\*\.[^*?\[]+$/.test(g)) {
                if (!db.exts[g.slice(2)]) db.exts[g.slice(2)] = mime
                if (!db.extOf[mime]) db.extOf[mime] = g.slice(2)
            }
            else if (!/[*?\[]/.test(g)) { if (!db.names[g]) db.names[g] = mime }
            else db.others.push([globToRegex(g), mime])
        }
        for (const line of subclassFile.text().split("\n")) {
            const [child, parent] = line.split(" ")
            if (parent) db.parents[child] = (db.parents[child] ?? []).concat([parent])
        }
        for (const line of aliasFile.text().split("\n")) {
            const [alias, mime] = line.split(" ")
            if (mime) db.aliases[alias] = mime
        }
        return db
    }

    function mimeOf(name) {
        const db = mimeDb
        const n = name.toLowerCase()
        if (db.names[n]) return db.names[n]
        // longest extension first: "a.tar.gz" tries "tar.gz" before "gz"
        for (let dot = n.indexOf("."); dot >= 0; dot = n.indexOf(".", dot + 1)) {
            const m = db.exts[n.slice(dot + 1)]
            if (m) return m
        }
        for (const [re, m] of db.others) if (re.test(n)) return m
        return ""
    }

    // Is `mime` the same as, or a subtype of, `pattern` ("image/*" works too)?
    function isA(mime, pattern) {
        const db = mimeDb
        pattern = db.aliases[pattern] ?? pattern
        if (pattern === "*" || pattern === "*/*" || pattern === "application/octet-stream") return true
        const seen = {}
        const queue = [db.aliases[mime] ?? mime]
        while (queue.length) {
            const m = queue.shift()
            if (!m || seen[m]) continue
            seen[m] = true
            if (m === pattern) return true
            if (pattern.endsWith("/*") && m.startsWith(pattern.slice(0, -1))) return true
            for (const p of db.parents[m] ?? []) queue.push(p)
            if (m.startsWith("text/")) queue.push("text/plain")
        }
        return false
    }

    function globToRegex(glob) {
        let re = ""
        for (let i = 0; i < glob.length; i++) {
            const c = glob[i]
            const close = c === "[" ? glob.indexOf("]", i + 1) : -1
            if (c === "*") re += ".*"
            else if (c === "?") re += "."
            else if (close > i) {
                re += "[" + glob.slice(i + 1, close).replace(/^!/, "^").replace(/\\/g, "\\\\") + "]"
                i = close
            } else re += c.replace(/[.+^${}()|\[\]\\\/]/g, "\\$&")
        }
        return new RegExp("^" + re + "$", "i")
    }

    // SF symbol for a file row.
    function iconFor(name, isDir) {
        if (isDir) return "folder.fill"
        const m = mimeOf(name)
        if (m.startsWith("image/")) return "photo.fill"
        if (m.startsWith("video/")) return "film.fill"
        if (m.startsWith("audio/")) return "music.note"
        if (/zip|tar|compressed|rar|7z|xz|bzip|gzip|zstd|archive/.test(m)) return "zipper.page"
        if (m.startsWith("text/") || isA(m, "text/plain")) return "text.document.fill"
        return "document.fill"
    }
}
