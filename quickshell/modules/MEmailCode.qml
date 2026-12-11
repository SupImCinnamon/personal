pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils
import qs.components.bridges

// State for the email one-time-code watcher.  The actual mailbox work happens
// in scripts/email_code_daemon.py; this singleton supervises that process and
// keeps the island-facing state small and bounded.
Singleton {
    id: root

    readonly property string configPath: Quickshell.shellDir + "/email-code.json"
    readonly property string daemonPath: Quickshell.shellDir + "/scripts/email_code_daemon.py"
    readonly property string clipboardPath: Quickshell.shellDir + "/scripts/secure_clipboard.py"
    readonly property string setupCommand: "python3 " + Quickshell.shellDir + "/scripts/email_code_setup.py --provider gmail"
    readonly property bool niriAvailable: Quickshell.env("NIRI_SOCKET") !== ""

    // Shared geometry for the secure code card.  EmailCodeExpanded.qml and
    // bar/EmailCodeSecureOverlay.qml both use these values so the overlay sits
    // exactly on top of the masked card.
    readonly property int cardX: 16
    readonly property int cardY: 60
    readonly property int cardWidth: 488
    readonly property int cardHeight: 104

    property bool armed: false
    property string state: "idle"      // idle | connecting | watching | found | expired | timeout | error
    property string account: ""
    property string source: ""         // origin reported by the Firefox extension
    property string code: ""
    property string sender: ""
    property double receivedAt: 0
    property double expiresAt: 0
    property string messageId: ""
    property bool codeExpired: false
    property bool revealed: false
    property bool copied: false
    property double copiedAt: 0
    property double now: Date.now()
    property string errorKind: ""
    property string errorText: ""
    property string lastStatus: ""
    property bool restarting: false
    property bool copyPending: false
    property bool screencastActive: false
    property string copyError: ""
    property bool configExists: false
    property double detectedAt: 0
    property int lastLatencyMs: 0

    readonly property bool hasCode: code !== "" && !codeExpired
    readonly property bool expired: codeExpired
    readonly property bool secureOverlayActive: hasCode && revealed && !screencastActive
    readonly property bool configured: configExists
    readonly property string maskedCode: "••• •••"
    readonly property string codeGrouped: formatCode(code)
    readonly property string accountLabel: account !== "" ? account : "your inbox"

    readonly property int expirySeconds: hasCode
        ? Math.max(0, Math.ceil((expiresAt - now) / 1000)) : 0
    readonly property string expiryLabel: formatSeconds(expirySeconds)
    readonly property int clipboardSeconds: copied
        ? Math.max(0, Math.ceil((copiedAt + Config.emailClipboardClearSeconds * 1000 - now) / 1000)) : 0
    readonly property string clipboardLabel: formatSeconds(clipboardSeconds)

    signal watchEnded()

    function cleanText(value, maxLength) {
        return String(value ?? "")
            .replace(/[\u0000-\u001f\u007f]+/g, " ")
            .replace(/[\u202a-\u202e\u2066-\u2069]/g, "")
            .replace(/\s+/g, " ")
            .trim()
            .slice(0, maxLength)
    }

    function normalizeCode(value) {
        const s = String(value ?? "")
            .replace(/[\s\u200b-\u200d\ufeff]+/g, "")
            .replace(/[^A-Za-z0-9-]/g, "")
            .toUpperCase()
        return s.length >= 4 && s.length <= 10 ? s : ""
    }

    function redactCode(text, value) {
        if (!text || !value) return text
        const chars = String(value).replace(/[^A-Za-z0-9]/g, "")
        if (chars === "") return text
        const escape = c => c.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")
        const pattern = new RegExp(chars.split("").map(escape).join("[\\s\\-\\u2010-\\u2015]*"), "gi")
        return String(text).replace(pattern, "••••••")
    }

    function formatCode(value) {
        if (!value) return ""
        if (value.includes("-")) return value
        if (/^\d{6}$/.test(value)) return value.slice(0, 3) + " " + value.slice(3)
        if (/^\d{8}$/.test(value)) return value.slice(0, 4) + " " + value.slice(4)
        if (value.length > 4) return value.replace(/(.{3})(?=.)/g, "$1 ")
        return value
    }

    function formatSeconds(total) {
        const n = Math.max(0, Math.floor(total))
        return Math.floor(n / 60) + ":" + String(n % 60).padStart(2, "0")
    }

    function refreshConfigState() {
        root.configExists = configFile.text().trim() !== ""
    }

    function arm(origin) {
        if (origin) root.source = root.cleanText(origin, 120)
        root.refreshConfigState()
        if (root.armed && watcher.running) {
            // The 10-minute window belongs to the first call; do not extend it
            // indefinitely when the extension sees several login-ish pages.
            return
        }

        root.armed = true
        root.state = "connecting"
        root.errorKind = ""
        root.errorText = ""
        root.lastStatus = ""
        root.copyError = ""
        root.code = ""
        root.sender = ""
        root.receivedAt = 0
        root.expiresAt = 0
        root.messageId = ""
        root.codeExpired = false
        root.revealed = false
        root.copied = false
        root.copiedAt = 0
        root.copyPending = false
        root.now = Date.now()
        root.screencastActive = false
        watchTimer.restart()
        revealTimer.stop()
        expiryClearTimer.stop()
        if (!watcher.running) watcher.running = true
    }

    function stopWatching(reason) {
        root.armed = false
        watcher.running = false
        watchTimer.stop()
        revealTimer.stop()
        root.revealed = false
        if (root.hasCode) {
            root.state = "found"
        } else if (reason === "timeout") {
            root.state = "timeout"
            root.watchEnded()
        } else {
            root.state = "idle"
        }
    }

    function dismiss() {
        root.stopWatching("manual")
        root.code = ""
        root.sender = ""
        root.receivedAt = 0
        root.expiresAt = 0
        root.messageId = ""
        root.codeExpired = false
        root.revealed = false
        root.copied = false
        root.copiedAt = 0
        root.copyError = ""
        root.screencastActive = false
        root.state = "idle"
        root.source = ""
        expiryClearTimer.stop()
    }

    function checkNow() {
        if (!root.armed) {
            root.arm(root.source)
            return
        }
        root.restarting = true
        watcher.running = false
        restartTimer.restart()
    }

    function startCopy() {
        if (!root.hasCode) {
            root.copyPending = false
            return
        }
        copyProc.running = true
        root.copied = true
        root.copiedAt = Date.now()
        root.now = Date.now()
    }

    function toggleReveal() {
        if (!root.hasCode || root.screencastActive) return
        root.revealed = !root.revealed
        if (root.revealed) {
            root.now = Date.now()
            revealTimer.restart()
        } else {
            revealTimer.stop()
        }
    }

    function hideCode() {
        root.revealed = false
        revealTimer.stop()
    }

    function copyCode() {
        if (!root.hasCode) return
        root.copyError = ""
        if (copyProc.running) {
            root.copyPending = true
            copyProc.running = false
        } else {
            root.startCopy()
        }
    }

    function handleEvent(line) {
        let event
        try {
            event = JSON.parse(line)
        } catch (e) {
            return
        }
        if (!event || typeof event !== "object") return

        if (event.type === "status") {
            const s = String(event.state ?? "")
            if (s === "connecting") {
                if (root.armed) root.state = root.hasCode ? "found" : "connecting"
                if (event.account) root.account = root.cleanText(event.account, 120)
            } else if (s === "watching") {
                // Reaching this state proves the config was usable, even if
                // the FileView watcher missed a file creation event.
                root.configExists = true
                if (root.armed) root.state = root.hasCode ? "found" : "watching"
                if (event.account) root.account = root.cleanText(event.account, 120)
                root.lastStatus = ""
            } else if (s === "reconnecting") {
                if (root.armed) root.state = root.hasCode ? "found" : "connecting"
                root.lastStatus = root.cleanText(event.message ?? "", 160)
            } else if (s === "stopped") {
                if (root.armed) {
                    root.stopWatching(root.hasCode ? "manual" : "timeout")
                }
            }
        } else if (event.type === "code") {
            root.acceptCode(event)
        } else if (event.type === "error") {
            root.acceptError(event)
        }
    }

    function acceptCode(event) {
        const value = root.normalizeCode(event.code)
        if (!value) return
        if (root.hasCode && root.messageId !== "" && root.messageId === String(event.messageId ?? ""))
            return
        const received = Number(event.received)
        if (root.receivedAt > 0 && received > 0 && received < root.receivedAt) return

        const nowMs = Date.now()
        const receivedMs = received > 0 && Math.abs(received - nowMs) < 24 * 3600 * 1000
            ? received : nowMs
        const expiresMs = Number(event.expires) > receivedMs
            ? Number(event.expires)
            : receivedMs + Config.emailCodeTtlMinutes * 60 * 1000
        if (expiresMs <= nowMs) return

        root.code = value
        root.sender = root.redactCode(root.cleanText(event.sender ?? "", 180), value)
        root.receivedAt = receivedMs
        root.expiresAt = Math.min(expiresMs, receivedMs + 30 * 60 * 1000)
        root.detectedAt = Number(event.detected) > 0 ? Number(event.detected) : nowMs
        root.lastLatencyMs = Math.max(0, nowMs - root.detectedAt)
        root.messageId = root.cleanText(event.messageId ?? "", 240)
        root.codeExpired = false
        root.revealed = false
        root.copied = false
        root.copiedAt = 0
        root.copyPending = false
        root.copyError = ""
        root.now = Date.now()
        root.state = "found"
        root.errorKind = ""
        root.errorText = ""
        expiryClearTimer.stop()
        root.refreshCasts()
    }

    function acceptError(event) {
        root.errorKind = root.cleanText(event.kind ?? "error", 40)
        root.errorText = root.cleanText(event.message ?? "", 200)
        root.state = "error"
        root.armed = false
        watcher.running = false
        watchTimer.stop()
        root.revealed = false
        revealTimer.stop()
    }

    function handleStderr(line) {
        // The daemon is deliberately quiet.  Keep a short diagnostic for the
        // UI but never write mail content or codes to the journal.
        const text = root.cleanText(line, 180)
        if (text !== "") root.lastStatus = text
    }

    function onWatcherExited(exitCode, exitStatus) {
        if (root.restarting) {
            root.restarting = false
            restartTimer.stop()
            if (root.armed) {
                root.state = root.hasCode ? "found" : "connecting"
                watcher.running = true
            }
            return
        }
        revealTimer.stop()
        root.revealed = false
        if (root.state === "error") {
            root.armed = false
            return
        }
        if (root.armed) {
            root.armed = false
            root.state = "error"
            root.errorKind = "crashed"
            root.errorText = "The email watcher stopped unexpectedly."
        }
        watchTimer.stop()
    }

    function parseCasts(text) {
        try {
            const casts = JSON.parse(text)
            if (Array.isArray(casts) && casts.length > 0) {
                root.screencastActive = true
                root.revealed = false
                revealTimer.stop()
            } else if (PortalBridge.activeCasts.length === 0) {
                root.screencastActive = false
            }
        } catch (e) {
            // niri not available or transient output; leave the state alone.
        }
    }

    function refreshCasts() {
        if (root.niriAvailable && root.hasCode && !castsProc.running)
            castsProc.running = true
    }

    FileView {
        id: configFile
        path: root.configPath
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoaded: root.refreshConfigState()
        onFileChanged: root.refreshConfigState()
        onLoadFailed: root.configExists = false
    }

    Component.onCompleted: root.refreshConfigState()

    Process {
        id: watcher
        command: ["python3", root.daemonPath, "--config", root.configPath,
                  "--watch-minutes", String(Config.emailWatchMinutes)]
        running: false
        stdinEnabled: false
        stdout: SplitParser {
            onRead: data => root.handleEvent(data)
        }
        stderr: SplitParser {
            onRead: data => root.handleStderr(data)
        }
        onExited: (exitCode, exitStatus) => root.onWatcherExited(exitCode, exitStatus)
    }

    Process {
        id: copyProc
        command: ["python3", root.clipboardPath,
                  "--clear-after", String(Config.emailClipboardClearSeconds)]
        running: false
        stdinEnabled: true
        onStarted: copyProc.write(root.code + "\n")
        onExited: {
            if (root.copyPending) {
                root.copyPending = false
                root.startCopy()
            }
        }
        stdout: SplitParser {
            onRead: data => {
                try {
                    const result = JSON.parse(data)
                    if (result && result.ok === false) {
                        root.copyError = root.cleanText(result.error ?? "copy failed", 120)
                        root.copied = false
                    }
                } catch (e) {}
            }
        }
        stderr: StdioCollector {}
    }

    Process {
        id: castsProc
        command: ["niri", "msg", "--json", "casts"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.parseCasts(text)
        }
        stderr: StdioCollector {}
    }

    Timer {
        id: watchTimer
        interval: Config.emailWatchMinutes * 60 * 1000
        repeat: false
        onTriggered: root.stopWatching("timeout")
    }

    Timer {
        id: restartTimer
        interval: 2000
        repeat: false
        onTriggered: {
            if (!root.restarting) return
            if (watcher.running) {
                restartTimer.restart()
                return
            }
            root.restarting = false
            if (!root.armed) return
            root.state = root.hasCode ? "found" : "connecting"
            watcher.running = true
        }
    }

    Timer {
        id: revealTimer
        interval: 12000
        repeat: false
        onTriggered: root.revealed = false
    }

    Timer {
        id: expiryClearTimer
        interval: 60000
        repeat: false
        onTriggered: {
            if (!root.codeExpired) return
            root.code = ""
            root.expiresAt = 0
            root.revealed = false
        }
    }

    Timer {
        id: nowTimer
        interval: 1000
        repeat: true
        running: root.code !== ""
        onTriggered: {
            root.now = Date.now()
            if (root.code !== "" && !root.codeExpired && root.now >= root.expiresAt) {
                root.codeExpired = true
                root.revealed = false
                revealTimer.stop()
                root.state = root.armed ? "watching" : "expired"
                expiryClearTimer.restart()
            }
        }
    }

    Timer {
        id: castTimer
        interval: 5000
        repeat: true
        running: root.hasCode && root.niriAvailable
        onTriggered: root.refreshCasts()
    }

    Connections {
        target: PortalBridge
        function onActiveCastsChanged() {
            if (PortalBridge.activeCasts.length > 0) {
                root.screencastActive = true
                root.revealed = false
                revealTimer.stop()
            } else {
                if (!root.niriAvailable) root.screencastActive = false
                root.refreshCasts()
            }
        }
    }
}
