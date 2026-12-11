pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth

// BlueZ state for the control center.
Singleton {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool available: adapter !== null
    readonly property bool enabled: adapter?.enabled ?? false

    readonly property var connectedDevices: {
        if (!adapter) return []
        return adapter.devices.values.filter(d => d.connected)
    }

    readonly property string detail: {
        if (!available) return "Unavailable"
        if (!enabled) return "Off"
        if (connectedDevices.length === 0) return "Not connected"
        const d = connectedDevices[0]
        const battery = d.batteryAvailable ? " · " + Math.round(d.battery * 100) + "%" : ""
        return d.name + (connectedDevices.length > 1 ? " +" + (connectedDevices.length - 1) : "") + battery
    }

    readonly property var deviceList: {
        if (!adapter) return []
        const list = adapter.devices.values.slice()
        list.sort((a, b) => (b.connected ? 1 : 0) - (a.connected ? 1 : 0)
                         || ((b.paired || b.bonded) ? 1 : 0) - ((a.paired || a.bonded) ? 1 : 0)
                         || (a.name || a.deviceName || a.address || "")
                                .localeCompare(b.name || b.deviceName || b.address || ""))
        return list
    }

    function toggle() {
        if (adapter) adapter.enabled = !adapter.enabled
    }

    function setScanning(on) {
        if (adapter && adapter.discovering !== on) adapter.discovering = on
    }

    function deviceStatus(d) {
        if (!d) return ""
        if (d.pairing) return "Pairing…"
        if (d.connected) return "Connected"
        return (d.paired || d.bonded || d.trusted) ? "Paired" : "Nearby"
    }

    function deviceIcon(d) {
        const i = d?.icon ?? ""
        if (i.includes("headset") || i.includes("headphone") || i.includes("audio")) return "headphones"
        if (i.includes("keyboard")) return "keyboard"
        if (i.includes("mouse")) return "computermouse.fill"
        if (i.includes("game") || i.includes("joystick")) return "gamecontroller.fill"
        if (i.includes("phone")) return "iphone"
        return "antenna.radiowaves.left.and.right"
    }

    function toggleDevice(d) {
        if (!d) return
        if (d.connected) d.disconnect()
        else if (d.paired || d.bonded || d.trusted) d.connect()
        else d.pair()
    }
}
