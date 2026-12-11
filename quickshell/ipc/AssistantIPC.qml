import Quickshell.Io
import qs.bar
import qs.modules

IpcHandler {
    target: "assistant"

    function openAssistant(): void {
        MAssistant.start()
        Island.open("assistant")
    }
    function closeAssistant(): void { Island.close("assistant") }
    function toggleAssistant(): void {
        if (Island.panel !== "assistant") MAssistant.start()
        Island.toggle("assistant")
    }

    function start(): void {
        MAssistant.start()
    }

    function stopBackend(): void {
        MAssistant.stopBackend()
    }

    function openQuick(): void {
        MAssistant.setMode("quick")
        Island.open("assistant")
    }

    function openChat(): void {
        MAssistant.setMode("chat")
        Island.open("assistant")
    }

    // Toggle helpers for the Niri binds.
    function quick(): void {
        if (Island.panel === "assistant" && MAssistant.mode === "quick" && Island.expanded)
            Island.close("assistant")
        else
            openQuick()
    }

    function chat(): void {
        if (Island.panel === "assistant" && MAssistant.mode === "chat" && Island.expanded)
            Island.close("assistant")
        else
            openChat()
    }

    function newChat(): void {
        MAssistant.newSession()
        Island.open("assistant")
    }

    function voice(): void {
        MAssistant.setMode("chat")
        Island.open("assistant")
        MAssistant.setVoice(true)
    }

    function stopVoice(): void {
        MAssistant.setVoice(false)
    }

    function mute(): void {
        MAssistant.setMuted(true)
    }

    function unmute(): void {
        MAssistant.setMuted(false)
    }

    function settings(): void {
        if (MAssistant.settingsOpen) {
            MAssistant.settingsOpen = false
            return
        }
        MAssistant.setMode("chat")
        Island.open("assistant")
        MAssistant.settingsOpen = true
    }

    function toggleCoda(): void {
        MAssistant.toggleSpecialist()
    }

    function stop(): void {
        MAssistant.stop()
    }

    function confirmAllow(): void {
        MAssistant.confirm(true)
    }

    function confirmDeny(): void {
        MAssistant.confirm(false)
    }

    function say(text: string): void {
        MAssistant.say(text)
    }

    function deleteSession(id: string): void {
        MAssistant.deleteSession(id)
    }

    function askQuick(text: string): void {
        MAssistant.sendQuick(text)
    }

    function ask(text: string): void {
        MAssistant.setMode("chat")
        Island.open("assistant")
        MAssistant.sendMessage(text)
    }

    function attach(path: string): void {
        MAssistant.addAttachments(["file://" + encodeURI(path)], "")
        MAssistant.setMode("chat")
        Island.open("assistant")
    }
}
