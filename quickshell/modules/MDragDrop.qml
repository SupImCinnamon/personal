pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

// Everything about a drag hovering the island (shared by both screens).
//
// kind: "file"  - local file(s), the island expands into the action tiles
//       "video" - a YouTube / X link, the island stays compact and downloads on drop
Singleton {
    id: root

    property bool dragging: false
    readonly property bool downloading: ytdl.running
    readonly property bool active: dragging || downloading

    property string kind: ""
    property var urls: []
    property string videoUrl: ""

    // file info, filled in asynchronously
    property string name: ""
    property string meta: ""
    property int count: 0
    property string fileType: ""   // image | video | folder | text | other

    // action tiles; hover state is kept here so both islands highlight the same tile
    readonly property var actions: [
        { id: "convert", icon: Icons.convert, label: "Convert" },
        { id: "ocr",     icon: Icons.scanText, label: "Extract text" },
        { id: "resize",  icon: Icons.symbols["arrow.up.left.and.arrow.down.right"], label: "Resize" },
        { id: "copy",    icon: Icons.symbols["document.on.document"], label: "Copy" }
    ]
    readonly property var formats: [
        { id: "jpeg", label: "JPEG" },
        { id: "png",  label: "PNG" },
        { id: "webp", label: "WebP" },
        { id: "avif", label: "AVIF" }
    ]
    property string hoveredAction: ""
    property string hoveredFormat: ""
    property bool chipsOpen: false
    property string lastFormat: "webp"

    readonly property string downloadDir: Quickshell.env("HOME") + "/Videos/YTDLP"
    readonly property var videoHosts: ["youtube.com", "youtu.be", "music.youtube.com", "x.com", "twitter.com"]

    // Returns a normalised URL if `s` is a link to a downloadable video, else "".
    function parseVideoUrl(s) {
        let u
        try { u = new URL(String(s).trim()) } catch (e) { return "" }
        if (u.protocol !== "https:" && u.protocol !== "http:") return ""
        const host = u.hostname.replace(/^(www|m)\./, "")
        return videoHosts.includes(host) ? u.toString() : ""
    }

    // ---- called by the island's DropArea ----------------------------------

    function enter(drag) {
        reset()
        const first = drag.hasUrls ? drag.urls[0].toString() : ""
        const video = parseVideoUrl(first || drag.text)

        if (video) {
            videoUrl = video
            kind = "video"
        } else if (first.startsWith("file://")) {
            const list = []
            for (let i = 0; i < drag.urls.length; i++) list.push(drag.urls[i].toString())
            urls = list
            count = list.length
            const path = decodeURIComponent(first.slice("file://".length))
            name = path.split("/").pop()
            info.path = path
            info.running = true
            kind = "file"
        } else {
            return   // plain text / other links: ignore
        }
        dragging = true
    }

    function leave() {
        reset()
    }

    function drop() {
        if (!dragging) return
        if (kind === "video") {
            if (!ytdl.running) {
                ytdl.url = videoUrl
                ytdl.running = true
            }
        } else if (kind === "file") {
            const action = hoveredFormat ? "convert" : hoveredAction
            const format = hoveredFormat || (action === "convert" ? lastFormat : "")
            if (hoveredFormat) lastFormat = hoveredFormat
            if (action) runAction(action, format)
        }
        reset()
    }

    // `target` is { kind: "action" | "format" | "none", id }
    function hover(target) {
        hoveredFormat = target.kind === "format" ? target.id : ""
        hoveredAction = target.kind === "action" ? target.id
                      : target.kind === "format" ? "convert" : ""
    }

    // TODO: actions are not implemented yet.
    function runAction(action, format) {
        console.log("[dragdrop]", action, format, urls)
    }

    function reset() {
        dragging = false
        kind = ""
        urls = []
        videoUrl = ""
        name = ""
        meta = ""
        count = 0
        fileType = ""
        hoveredAction = ""
        hoveredFormat = ""
        chipsOpen = false
        dwell.stop()
        collapseChips.stop()
        info.running = false
    }

    // ---- format chips open after hovering "Convert" for a moment ----------

    onHoveredActionChanged: {
        if (hoveredAction === "convert") {
            collapseChips.stop()
            if (!chipsOpen) dwell.restart()
        } else {
            dwell.stop()
            if (chipsOpen) collapseChips.restart()
        }
    }

    Timer { id: dwell; interval: 300; onTriggered: root.chipsOpen = true }
    Timer { id: collapseChips; interval: 150; onTriggered: root.chipsOpen = false }

    // ---- processes --------------------------------------------------------

    Process {
        id: info
        property string path
        command: ["sh", "-c",
            'if [ -d "$1" ]; then echo inode/directory; ls -A -- "$1" | wc -l; '
          + 'else file -L -b --mime-type -- "$1"; stat -L -c %s -- "$1"; fi',
            "sh", path]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n")
                const mime = lines[0] ?? ""
                const n = parseInt(lines[1]) || 0

                if (mime === "inode/directory") {
                    root.fileType = "folder"
                    root.meta = "Folder, " + n + (n === 1 ? " item" : " items")
                    return
                }
                root.fileType = mime.startsWith("image/") ? "image"
                              : mime.startsWith("video/") ? "video"
                              : mime.startsWith("text/")  ? "text"
                              : "other"
                root.meta = Util.describeMime(mime) + ", " + Util.formatSize(n)
            }
        }
    }

    Process {
        id: ytdl
        property string url
        command: ["yt-dlp", "-f", "bv*+ba/b", "--merge-output-format", "mp4",
                  "--no-playlist", "-P", root.downloadDir, url]
        onExited: code => {
            if (code !== 0) console.warn("[dragdrop] yt-dlp exited with", code, "for", url)
        }
    }
}
