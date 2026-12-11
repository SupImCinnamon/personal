pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Small system toggles and hardware controls shown in the control center.
Singleton {
    id: root

    // ---- night light ------------------------------------------------------
    // Follows the actual process, so it can't drift if wlsunset dies.
    readonly property bool nightLight: nightLightProc.running

    function toggleNightLight() {
        nightLightProc.running = !nightLightProc.running
    }

    Process {
        id: nightLightProc
        command: ["wlsunset", "-t", "5000"]
    }

    // ---- brightness (ddcutil) --------------------------------------------
    // External monitors only; DP-3 is display 2 for ddcutil on this machine.
    readonly property int ddcDisplay: 2
    property int brightnessMax: 100
    property real brightness: 1

    // Guards the read-back from being written straight back to the monitor.
    property bool applying: false
    property int pendingValue: 100

    onBrightnessChanged: {
        if (applying) return
        pendingValue = Math.round(Math.max(0, Math.min(1, brightness)) * brightnessMax)
        applyTimer.restart()
    }

    property double lastReadAt: 0

    function refreshBrightness(force) {
        const now = Date.now()
        if (readProc.running) return
        if (!force && now - lastReadAt < 15000) return
        lastReadAt = now
        readProc.running = true
    }

    function applyBrightness() {
        // ddcutil is slow; keep the newest value until the current write finishes.
        if (setProc.running) {
            applyTimer.restart()
            return
        }
        setProc.value = pendingValue
        setProc.running = true
    }

    Timer {
        id: applyTimer
        interval: 150
        onTriggered: root.applyBrightness()
    }

    Process {
        id: readProc
        command: ["ddcutil", "getvcp", "10", "--terse", "--display", String(root.ddcDisplay)]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = text.match(/VCP\s+10\s+C\s+(\d+)\s+(\d+)/)
                if (!m) return
                root.brightnessMax = parseInt(m[2]) || 100
                root.applying = true
                root.brightness = Math.max(0, Math.min(1, parseInt(m[1]) / root.brightnessMax))
                root.applying = false
            }
        }
    }

    Process {
        id: setProc
        property int value: 100
        command: ["ddcutil", "setvcp", "10", String(value), "--display", String(root.ddcDisplay)]
    }

    // ---- power ------------------------------------------------------------
    function suspend() { Quickshell.execDetached(["systemctl", "suspend"]) }
    function reboot() { Quickshell.execDetached(["systemctl", "reboot"]) }
    function logout() { Quickshell.execDetached(["niri", "msg", "action", "quit"]) }
    function powerOff() { Quickshell.execDetached(["systemctl", "poweroff"]) }
}
