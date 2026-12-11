pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// One backend for the whole shell. Sessions, the model server and voice all
// live in the Python process; this singleton mirrors their state into QML.
Singleton {
    id: root

    property string python: "/run/media/cinnamon/NovaMK2/LinuxAssistant/assistant/.venv/bin/python"
    property string backend: "/run/media/cinnamon/NovaMK2/LinuxAssistant/assistant/backend.py"

    // ---- server / ui state ------------------------------------------------
    property string phase: "stopped"   // stopped|loading|idle|thinking|tool|specialist|speaking|listening|transcribing|ingesting|error
    readonly property bool busy: ["thinking", "tool", "specialist", "speaking", "transcribing", "ingesting"].includes(phase)
    readonly property bool loading: phase === "loading"
    readonly property alias backendRunning: proc.running
    property bool serverReady: false
    property string serverError: ""
    property string errorText: ""

    property string mode: "quick"      // quick | chat
    property bool sidebarOpen: true
    property bool settingsOpen: false
    property bool deepThink: false

    // ---- sessions ---------------------------------------------------------
    property var sessions: []
    property string activeSessionId: ""
    property string activeTitle: "New chat"
    property bool sessionPending: false
    property var participants: ["iris"]
    property string sessionFilter: ""
    readonly property var filteredSessions: {
        const q = sessionFilter.trim().toLowerCase()
        if (!q) return sessions
        return sessions.filter(s => ((s.title || "") + " " + (s.preview || "")).toLowerCase().includes(q))
    }

    readonly property alias messages: messageModel
    ListModel { id: messageModel }

    // ---- quick commands ---------------------------------------------------
    readonly property alias quickMessages: quickModel
    ListModel { id: quickModel }
    property string quickUser: ""
    property string quickAnswer: ""
    property bool quickBusy: false
    property int quickSeq: 0

    // ---- attachments ------------------------------------------------------
    property var pendingAttachments: []

    // ---- voice ------------------------------------------------------------
    property bool voiceActive: false
    property bool voiceMuted: false
    property string voiceState: "idle"
    property real voiceLevelIn: 0
    property real voiceLevelOut: 0
    property string lastTranscript: ""
    property bool lastInputDictated: false
    property var devices: ({ input: [], output: [] })
    signal dictationReceived(string text)

    // ---- config / models --------------------------------------------------
    property var config: ({})
    readonly property bool specialistEnabled: !!(config && config.specialist && config.specialist.enabled)
    readonly property string generalName: (config && config.general && config.general.display_name) || "Iris"
    readonly property string specialistName: (config && config.specialist && config.specialist.display_name) || "Coda"
    property var modelAliases: ({ general: "iris", specialist: "coda" })
    property var modelStatus: ({})
    property var modelList: []
    property string serverBaseUrl: ""
    property bool serverOwned: false

    // ---- confirm / toast / context ---------------------------------------
    property var pendingConfirm: null
    property string toastText: ""
    property string toastKind: "info"
    property int contextUsed: 0
    property int contextMax: 0

    property int crashCount: 0
    property bool shuttingDown: false
    property bool intentionalStop: false
    property var pendingSend: null

    // ======================================================================
    // backend process
    // ======================================================================
    Process {
        id: proc
        command: [root.python, root.backend]
        running: false
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.handle(line) }
        stderr: SplitParser { onRead: line => console.warn("[assistant]", line) }
        onExited: (code, status) => {
            if (root.shuttingDown) return
            if (root.intentionalStop) {
                root.intentionalStop = false
                stopTimer.stop()
                root.phase = "stopped"
                root.serverReady = false
                root.modelStatus = ({})
                root.voiceActive = false
                root.voiceState = "idle"
                root.quickBusy = false
                root.pendingConfirm = null
                root.pendingSend = null
                return
            }
            root.phase = "error"
            root.quickBusy = false
            root.serverReady = false
            root.errorText = "Assistant backend exited (code " + code + ")."
            if (root.crashCount < 2) {
                root.crashCount++
                restartTimer.start()
            }
        }
    }

    Timer {
        id: stopTimer
        interval: 10000
        onTriggered: if (proc.running) proc.running = false
    }

    Timer {
        id: restartTimer
        interval: 1500
        onTriggered: root.restart()
    }

    Timer {
        id: toastTimer
        interval: 3800
        onTriggered: root.toastText = ""
    }

    Timer {
        id: sessionPendingTimer
        interval: 4000
        onTriggered: root.sessionPending = false
    }

    Timer {
        id: dictationTimer
        interval: 15000
        onTriggered: root.lastInputDictated = false
    }

    function send(obj) {
        if (!proc.running) return false
        proc.write(JSON.stringify(obj) + "\n")
        return true
    }

    function start(manual) {
        if (proc.running) return
        if (manual !== false) crashCount = 0
        intentionalStop = false
        shuttingDown = false
        phase = "loading"
        serverReady = false
        serverError = ""
        errorText = ""
        proc.running = true
    }

    function stopBackend() {
        pendingSend = null
        if (!proc.running) {
            phase = "stopped"
            return
        }
        intentionalStop = true
        send({ type: "shutdown" })
        stopTimer.start()
    }

    function restart() {
        start(false)
    }

    function retry() {
        errorText = ""
        serverError = ""
        if (!proc.running) {
            start()
            return
        }
        phase = "loading"
        send({ type: "models.load", alias: modelAliases.general })
        send({ type: "models.status" })
    }

    Component.onDestruction: {
        shuttingDown = true
        if (proc.running) send({ type: "shutdown" })
        proc.running = false
    }

    // ======================================================================
    // event handling
    // ======================================================================
    function handle(line) {
        let e
        try { e = JSON.parse(line) } catch (err) { return }
        switch (e.event) {
        case "ready":
            config = e.config || {}
            sessions = e.sessions || []
            modelList = e.models || []
            activeSessionId = e.active_session || ""
            deepThink = !!(config.general && config.general.think)
            contextMax = Number(config.general?.ctx || 0)
            if (e.aliases) modelAliases = e.aliases
            if (e.server) { serverBaseUrl = e.server.base_url || ""; serverOwned = !!e.server.owned }
            if (mode === "chat") ensureChat()
            const pending = pendingSend
            pendingSend = null
            if (pending) {
                if (pending.kind === "quick") {
                    deepThink = !!pending.think
                    sendQuick(pending.text, pending.attachments, pending.speak)
                } else if (pending.kind === "voice") {
                    setVoice(true)
                } else {
                    send({ type: "chat.send", session_id: activeSessionId,
                           text: pending.text, attachments: pending.attachments,
                           mode: pending.mode, think: pending.think })
                    pendingAttachments = []
                }
            }
            break

        case "phase":
            phase = e.phase || "idle"
            if (phase !== "error") errorText = ""
            if (phase === "error") quickBusy = false
            break

        case "sessions":
            sessions = e.items || []
            break

        case "session.meta": {
            const m = e.session
            if (m && m.id) {
                const arr = sessions.slice()
                const i = arr.findIndex(s => s.id === m.id)
                if (i >= 0) arr[i] = Object.assign({}, arr[i], m)
                else arr.unshift(m)
                sessions = arr
                if (m.id === activeSessionId) activeTitle = m.title || "New chat"
            }
            break
        }

        case "session":
            if (e.session && (e.active === true || e.session.id === activeSessionId)) {
                sessionPending = false
                sessionPendingTimer.stop()
                const changed = e.session.id !== activeSessionId
                activeSessionId = e.session.id
                activeTitle = e.session.title || "New chat"
                participants = e.session.participants || ["iris"]
                messageModel.clear()
                if (changed) contextUsed = 0
                for (const m of e.session.messages || []) appendMessage(m)
            }
            break

        case "message.added":
            if (e.session_id === activeSessionId && e.message) appendMessage(e.message)
            break

        case "message.update":
            if (e.session_id === activeSessionId) updateMessage(e)
            break

        case "delta":
            if (e.session_id === activeSessionId) appendDelta(e.message_id, e.text)
            break

        case "reasoning":
            if (e.session_id === activeSessionId) appendReasoning(e.message_id, e.text)
            break

        case "tool":
            break

        case "context":
            contextUsed = Number(e.used || 0)
            contextMax = Number(e.max || 0)
            break

        case "error":
            errorText = e.message || "Unknown error"
            sessionPending = false
            sessionPendingTimer.stop()
            toast("error", errorText)
            break

        case "toast":
            toast(e.kind || "info", e.text || "")
            break

        case "confirm":
            pendingConfirm = e
            break

        case "models":
            modelAliases = e.aliases || modelAliases
            modelStatus = e.status || modelStatus
            break

        case "server":
            serverReady = !!e.ready
            serverError = e.error || ""
            serverBaseUrl = e.base_url || serverBaseUrl
            serverOwned = !!e.owned
            break

        case "config":
            config = e.config || {}
            break

        case "voice":
            handleVoice(e)
            break

        case "dictation":
            lastInputDictated = true
            dictationTimer.restart()
            dictationReceived(e.text || "")
            break

        case "devices":
            devices = e
            break

        case "quick.start":
            quickBusy = true
            quickAnswer = ""
            quickModel.append({ id: e.id || ("q" + (++quickSeq)), role: "assistant",
                                speaker: "iris", text: "", status: "streaming",
                                name: "", argsJson: "{}", result: "" })
            trimModel(quickModel, maxQuickMessages)
            break

        case "quick.delta":
            appendQuickDelta(e.id, e.text)
            break

        case "quick.tool":
            handleQuickTool(e)
            break

        case "quick.end":
            finishQuick(e.id, e.text)
            break

        case "quick.error":
            quickBusy = false
            quickModel.append({ id: "qe" + (++quickSeq), role: "error", speaker: "tool",
                                text: e.message || "Quick command failed", status: "error",
                                name: "", argsJson: "{}", result: "" })
            trimModel(quickModel, maxQuickMessages)
            toast("error", e.message || "Quick command failed")
            break

        case "bye":
            phase = intentionalStop ? "stopped" : "idle"
            break
        }
    }

    function handleVoice(e) {
        if (e.state !== undefined) voiceState = e.state
        if (e.level_in !== undefined) voiceLevelIn = Number(e.level_in)
        if (e.level_out !== undefined) voiceLevelOut = Number(e.level_out)
        if (e.transcript) lastTranscript = e.transcript
        if (e.state === "muted") voiceMuted = true
        else if (e.state === "listening" || e.state === "speaking" || e.state === "thinking") voiceMuted = false
        if (e.state === "idle") voiceActive = false
        else if (["listening", "thinking", "speaking", "transcribing", "muted"].includes(e.state)) voiceActive = true
    }

    // ======================================================================
    // message model helpers
    // ======================================================================
    function appendMessage(m) {
        if (!m || !m.id) return
        if (indexOfMessage(m.id) >= 0) return
        messageModel.append({
            id: String(m.id),
            role: String(m.role || ""),
            speaker: String(m.speaker || ""),
            text: String(m.text || ""),
            reasoning: String(m.reasoning || ""),
            status: String(m.status || "done"),
            display: String(m.display || ""),
            ts: String(m.ts || ""),
            attachmentsJson: JSON.stringify(m.attachments || []),
            toolCallsJson: JSON.stringify(m.tool_calls || []),
            name: String(m.name || ""),
            argsJson: JSON.stringify(m.args || {}),
            result: String(m.result || ""),
            voice: !!m.voice,
            truncated: !!m.truncated,
            usageJson: JSON.stringify(m.usage || null)
        })
        trimModel(messageModel, maxMessages)
    }

    // Updates almost always target the newest messages, so search from the end.
    function indexOfMessage(id) {
        for (let i = messageModel.count - 1; i >= 0; i--)
            if (messageModel.get(i).id === id) return i
        return -1
    }

    readonly property int maxMessages: 300
    readonly property int maxQuickMessages: 100

    function trimModel(model, max) {
        if (model.count > max) model.remove(0, model.count - max)
    }

    function updateMessage(e) {
        const i = indexOfMessage(e.message_id)
        if (i < 0) return
        if (e.text !== undefined) messageModel.setProperty(i, "text", String(e.text))
        if (e.reasoning !== undefined) messageModel.setProperty(i, "reasoning", String(e.reasoning))
        if (e.status !== undefined) messageModel.setProperty(i, "status", String(e.status))
        if (e.result !== undefined) messageModel.setProperty(i, "result", String(e.result))
        if (e.truncated !== undefined) messageModel.setProperty(i, "truncated", !!e.truncated)
        if (e.attachments !== undefined)
            messageModel.setProperty(i, "attachmentsJson", JSON.stringify(e.attachments || []))
        if (e.tool_calls !== undefined)
            messageModel.setProperty(i, "toolCallsJson", JSON.stringify(e.tool_calls || []))
        if (e.usage !== undefined)
            messageModel.setProperty(i, "usageJson", JSON.stringify(e.usage || null))
    }

    function appendDelta(id, text) {
        const i = indexOfMessage(id)
        if (i < 0) return
        messageModel.setProperty(i, "text", messageModel.get(i).text + (text || ""))
    }

    function appendReasoning(id, text) {
        const i = indexOfMessage(id)
        if (i < 0) return
        messageModel.setProperty(i, "reasoning", messageModel.get(i).reasoning + (text || ""))
    }

    // ======================================================================
    // quick helpers
    // ======================================================================
    function appendQuickDelta(id, text) {
        for (let i = quickModel.count - 1; i >= 0; i--) {
            if (quickModel.get(i).id === id) {
                quickModel.setProperty(i, "text", quickModel.get(i).text + (text || ""))
                return
            }
        }
    }

    function handleQuickTool(e) {
        if (e.state === "start") {
            quickModel.append({
                id: "qt" + (++quickSeq), role: "tool", speaker: "tool",
                text: e.name || "", status: "running", name: e.name || "",
                argsJson: JSON.stringify(e.args || {}), result: ""
            })
            trimModel(quickModel, maxQuickMessages)
        } else {
            for (let i = quickModel.count - 1; i >= 0; i--) {
                const row = quickModel.get(i)
                if (row.role === "tool" && row.status === "running" && row.name === (e.name || "")) {
                    quickModel.setProperty(i, "status", "done")
                    quickModel.setProperty(i, "result", String(e.result || ""))
                    break
                }
            }
        }
    }

    function finishQuick(id, text) {
        for (let i = quickModel.count - 1; i >= 0; i--) {
            if (quickModel.get(i).id === id) {
                quickModel.setProperty(i, "text", String(text || ""))
                quickModel.setProperty(i, "status", "done")
                break
            }
        }
        quickAnswer = String(text || "")
        quickBusy = false
        pendingAttachments = []
        phase = voiceActive ? "listening" : "idle"
    }

    // ======================================================================
    // actions
    // ======================================================================
    function ensureChat() {
        if (sessionPending) return
        if (activeSessionId !== "") return
        if (sessions.length > 0) openSession(sessions[0].id)
        else newSession()
    }

    function setMode(m) {
        if (!proc.running) start()
        mode = m
        if (m === "chat") ensureChat()
    }

    function newSession() {
        if (!proc.running) start()
        mode = "chat"
        sessionPending = true
        sessionPendingTimer.restart()
        activeSessionId = ""
        activeTitle = "New chat"
        participants = ["iris"]
        contextUsed = 0
        messageModel.clear()
        send({ type: "session.create", title: "New chat" })
    }

    function openSession(id) {
        if (!id) return
        if (!proc.running) start()
        mode = "chat"
        sessionPending = true
        sessionPendingTimer.restart()
        activeSessionId = id
        const s = sessions.find(x => x.id === id)
        if (s) {
            activeTitle = s.title || "New chat"
            participants = s.participants || ["iris"]
        }
        contextUsed = 0
        messageModel.clear()
        send({ type: "session.open", session_id: id })
    }

    function deleteSession(id) {
        send({ type: "session.delete", session_id: id })
    }

    function renameSession(id, title) {
        send({ type: "session.rename", session_id: id, title: title })
    }

    function setParticipants(list) {
        send({ type: "session.participants", session_id: activeSessionId, participants: list })
    }

    function toggleSpecialist() {
        send({ type: "config.set", patch: { specialist: { enabled: !specialistEnabled } } })
    }

    function sendMessage(text, attachments) {
        if (busy) {
            toast("info", generalName + " is still working. Stop it or wait.")
            return
        }
        const t = (text || "").trim()
        const atts = attachments || attachmentPayload()
        if (!t && atts.length === 0) return
        if (mode === "quick") {
            sendQuick(t, atts, voiceActive || lastInputDictated)
            return
        }
        if (!proc.running) {
            pendingSend = { kind: "chat", text: t, attachments: atts,
                            mode: voiceActive ? "voice" : "text", think: deepThink }
            pendingAttachments = []
            start()
            toast("info", "Starting " + generalName + "…")
            return
        }
        send({ type: "chat.send", session_id: activeSessionId, text: t,
               attachments: atts, mode: voiceActive ? "voice" : "text",
               think: deepThink })
        pendingAttachments = []
        errorText = ""
    }

    function sendQuick(text, attachments, speak) {
        if (busy) {
            toast("info", generalName + " is still working. Stop it or wait.")
            return
        }
        const t = (text || "").trim()
        const atts = attachments || attachmentPayload()
        if (!t && atts.length === 0) return
        if (!proc.running) {
            pendingSend = { kind: "quick", text: t, attachments: atts,
                            think: deepThink, speak: !!speak }
            pendingAttachments = []
            start()
            return
        }
        quickUser = t
        quickAnswer = ""
        quickBusy = true
        quickModel.clear()
        quickModel.append({ id: "qu" + (++quickSeq), role: "user", speaker: "user",
                            text: t, status: "done", name: "", argsJson: "{}", result: "" })
        send({ type: "chat.quick", text: t, attachments: atts, think: deepThink,
               speak: !!speak })
        pendingAttachments = []
        lastInputDictated = false
    }

    function promoteQuick() {
        if (!quickAnswer) return
        send({ type: "session.promoteQuick", user: quickUser, assistant: quickAnswer })
        mode = "chat"
    }

    function stop() {
        send({ type: "chat.stop" })
    }

    function regenerate() {
        send({ type: "chat.regenerate", session_id: activeSessionId, think: deepThink })
    }

    function setVoice(on) {
        if (on) {
            mode = "chat"
            if (!proc.running) {
                pendingSend = { kind: "voice", text: "", attachments: [], mode: "voice", think: deepThink }
                start()
                return
            }
            ensureChat()
            send({ type: "voice.start", session_id: activeSessionId })
            phase = "listening"
        } else {
            send({ type: "voice.stop" })
            voiceActive = false
            voiceState = "idle"
        }
    }

    function toggleVoice() {
        setVoice(!voiceActive)
    }

    function setMuted(muted) {
        voiceMuted = muted
        send({ type: "voice.mute", muted: muted })
    }

    function startPTT(dictating) {
        send({ type: "voice.ptt_start", dictating: !!dictating })
    }

    function stopPTT() {
        send({ type: "voice.ptt_stop" })
    }

    function say(text, speaker) {
        send({ type: "voice.say", text: text, speaker: speaker || "iris" })
    }

    function stopSpeaking() {
        send({ type: "voice.stop_speaking" })
    }

    function loadDevices() {
        send({ type: "voice.devices" })
    }

    function confirm(allow) {
        if (!pendingConfirm) return
        send({ type: "confirm", id: pendingConfirm.id, allow: !!allow })
        pendingConfirm = null
    }

    function setConfig(patch) {
        send({ type: "config.set", patch: patch })
    }

    function loadModels() {
        send({ type: "models.status" })
    }

    function unloadModels() {
        send({ type: "models.unload_all" })
    }

    function toast(kind, text) {
        toastKind = kind || "info"
        toastText = text || ""
        if (toastText) toastTimer.restart()
    }

    // ---- attachments ------------------------------------------------------
    function addAttachments(urls, text) {
        const out = pendingAttachments.slice()
        const add = (item) => {
            const key = item.url || item.path
            if (!key) return
            if (out.some(x => (x.url || x.path) === key)) return
            out.push(item)
        }
        const list = urls || []
        for (let i = 0; i < list.length; i++) {
            const s = list[i].toString()
            if (s.startsWith("file://")) {
                const path = decodeURIComponent(s.slice(7))
                add({ kind: "file", path: path, name: path.split("/").pop() || path, detail: "File" })
            } else if (s.startsWith("http://") || s.startsWith("https://")) {
                add({ kind: "url", url: s, name: s, detail: "Link" })
            }
        }
        if (text) {
            const t = String(text).trim()
            if (t.startsWith("http://") || t.startsWith("https://"))
                add({ kind: "url", url: t, name: t, detail: "Link" })
            else if (t.startsWith("file://"))
                add({ kind: "file", path: decodeURIComponent(t.slice(7)),
                      name: decodeURIComponent(t.slice(7)).split("/").pop(), detail: "File" })
        }
        if (out.length > 10) out.length = 10
        pendingAttachments = out
    }

    function removeAttachment(index) {
        const out = pendingAttachments.slice()
        out.splice(index, 1)
        pendingAttachments = out
    }

    function clearAttachments() {
        pendingAttachments = []
    }

    function attachmentPayload() {
        return pendingAttachments.map(a => a.url ? { url: a.url } : { path: a.path })
    }

    function attachmentName(a) {
        if (a.name && a.name !== a.url) return a.name
        const s = String(a.path || a.url || "")
        return s.split("/").pop() || s
    }

    // ---- misc -------------------------------------------------------------
    function relativeTime(iso) {
        if (!iso) return ""
        const d = new Date(iso)
        if (isNaN(d.getTime())) return ""
        const diff = (Date.now() - d.getTime()) / 1000
        if (diff < 60) return "now"
        if (diff < 3600) return Math.floor(diff / 60) + "m"
        if (diff < 86400) return Math.floor(diff / 3600) + "h"
        if (diff < 604800) return Math.floor(diff / 86400) + "d"
        return Qt.formatDate(d, "dd/MM")
    }

    function sessionParticipantsText(session) {
        const p = session && session.participants ? session.participants : []
        if (p.includes("coda")) return "Iris + Coda"
        return "Iris"
    }
}
