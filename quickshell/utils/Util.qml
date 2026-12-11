pragma Singleton
import QtQuick
import Quickshell

Singleton {
    function clamp(value, min, max) {
        return Math.min(Math.max(value, min), max)
    }

    function capitalize(val) {
        const s = String(val ?? "")
        return s.charAt(0).toUpperCase() + s.slice(1)
    }

    // 125 -> "2:05"
    function formatDuration(totalSeconds) {
        const s = Math.max(0, Math.floor(totalSeconds || 0))
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
    }

    function formatSize(bytes) {
        const units = ["B", "KB", "MB", "GB", "TB"]
        let i = 0
        while (bytes >= 1000 && i < units.length - 1) { bytes /= 1000; i++ }
        return (i === 0 ? bytes : bytes.toFixed(1)) + " " + units[i]
    }

    function describeMime(mime) {
        const overrides = { "x-matroska": "MKV", "quicktime": "MOV", "x-msvideo": "AVI" }
        const [kind, sub = ""] = mime.split("/")
        const raw = sub.split("+")[0].replace(/^(x-|vnd\.)/, "")
        const name = overrides[sub] ?? raw.toUpperCase()

        if (kind === "image" || kind === "video" || kind === "audio") return name + " " + kind
        if (mime === "application/pdf") return "PDF document"
        if (kind === "text") return "Text file"
        return name + " file"
    }

    // Name and icon for an app id ("firefox", "com.discordapp.Discord", "").
    function appInfo(id) {
        DesktopEntries.applications.values   // re-run once desktop entries are loaded
        const entry = id ? (DesktopEntries.byId(id) ?? DesktopEntries.heuristicLookup(id)) : null
        return {
            name: entry?.name || (id ? capitalize(id.split(".").pop()) : "An app"),
            icon: Quickshell.iconPath(entry?.icon ?? "", "application-x-executable")
        }
    }

    // Resolved icon for a notification: its own icon, then the requesting app's
    // desktop entry icon, then a generic application icon.
    function notificationIcon(notif) {
        DesktopEntries.applications.values   // re-run once desktop entries are loaded
        if (!notif) return ""
        const id = notif.desktopEntry || notif.appName || ""
        const entry = id ? (DesktopEntries.byId(id) ?? DesktopEntries.heuristicLookup(id)) : null
        const entryIcon = entry?.icon ?? ""
        return Quickshell.iconPath(notif.icon || notif.appIcon || entryIcon,
                                   "application-x-executable")
    }

    function volumeIcon(volume) {
        if (volume > 0.7) return Icons.symbols["speaker.wave.3.fill"]
        if (volume > 0.4) return Icons.symbols["speaker.wave.2.fill"]
        if (volume > 0)   return Icons.symbols["speaker.wave.1.fill"]
        return Icons.symbols["speaker.slash.fill"]
    }
}
