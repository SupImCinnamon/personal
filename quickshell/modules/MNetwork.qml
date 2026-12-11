pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Networking
import Quickshell.Io

// NetworkManager state for the control center.
Singleton {
    id: root

    readonly property var devices: Networking.devices.values
    readonly property var wifiDevice: devices.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wiredDevice: devices.find(d => d.type === DeviceType.Wired) ?? null
    readonly property var connectedWifi:
        wifiDevice?.networks?.values?.find(n => n.connected) ?? null

    readonly property bool wifiEnabled: Networking.wifiEnabled
    readonly property bool wifiConnected: connectedWifi !== null
    readonly property bool wiredConnected: wiredDevice?.connected ?? false

    readonly property string wifiDetail: !wifiDevice ? "Unavailable"
        : !wifiEnabled ? "Off"
        : wifiConnected ? connectedWifi.name
        : "Not connected"

    readonly property string wiredDetail: wiredConnected
        ? "Connected"
        : "Not connected"

    readonly property var wifiNetworks: wifiDevice?.networks?.values ?? []
    readonly property var wifiList: {
        const list = wifiNetworks.slice()
        list.sort((a, b) => (b.connected ? 1 : 0) - (a.connected ? 1 : 0)
                         || (b.known ? 1 : 0) - (a.known ? 1 : 0)
                         || (b.signalStrength ?? 0) - (a.signalStrength ?? 0)
                         || (a.name || "").localeCompare(b.name || ""))
        return list
    }

    property string wiredIp: ""

    readonly property var wiredInfo: {
        const d = wiredDevice
        if (!d) return [{ icon: "cable.connector", label: "Ethernet", value: "No wired device" }]
        return [
            { icon: "cable.connector", label: "Interface", value: d.name || "—" },
            { icon: "network", label: "IP address", value: wiredIp || "—" },
            { icon: "arrow.up.right", label: "Link speed", value: d.linkSpeed ? d.linkSpeed + " Mb/s" : "—" },
            { icon: "arrow.clockwise", label: "Autoconnect", value: d.autoconnect ? "On" : "Off" }
        ]
    }

    onWiredDeviceChanged: refreshWiredIp()

    function refreshWiredIp() {
        if (!wiredDevice) {
            wiredIp = ""
            return
        }
        if (ipProc.running) return
        ipProc.running = true
    }

    Process {
        id: ipProc
        command: ["nmcli", "-g", "IP4.ADDRESS", "device", "show", wiredDevice?.name ?? ""]
        stdout: StdioCollector {
            onStreamFinished: root.wiredIp = (text.trim().split("\n")[0] ?? "").split("/")[0]
        }
    }

    function toggleWifi() {
        if (wifiDevice) Networking.wifiEnabled = !Networking.wifiEnabled
    }

    function setScanning(on) {
        if (wifiDevice && wifiDevice.scannerEnabled !== on) wifiDevice.scannerEnabled = on
    }

    property var pendingNetwork: null
    property string pendingPassword: ""

    function canConnectWifi(n) {
        return n && (n.known
            || n.security === WifiSecurityType.Open
            || n.security === WifiSecurityType.Owe)
    }

    function needsPassword(n) {
        if (!n || n.known || n.connected) return false
        const s = n.security
        return s === WifiSecurityType.Wpa2Psk
            || s === WifiSecurityType.WpaPsk
            || s === WifiSecurityType.Sae
            || s === WifiSecurityType.StaticWep
            || s === WifiSecurityType.DynamicWep
    }

    function securityLabel(n) {
        if (!n) return ""
        switch (n.security) {
        case WifiSecurityType.Wpa2Psk: return "WPA2"
        case WifiSecurityType.Sae: return "WPA3"
        case WifiSecurityType.WpaPsk: return "WPA"
        case WifiSecurityType.StaticWep:
        case WifiSecurityType.DynamicWep: return "WEP"
        case WifiSecurityType.Wpa2Eap: return "WPA2 Enterprise"
        case WifiSecurityType.Wpa3SuiteB192: return "WPA3 Enterprise"
        case WifiSecurityType.WpaEap: return "WPA Enterprise"
        case WifiSecurityType.Leap: return "LEAP"
        case WifiSecurityType.Open: return "Open"
        case WifiSecurityType.Owe: return "OWE"
        default: return "Secured"
        }
    }

    function wifiStatus(n) {
        if (!n) return ""
        if (n.connected) return "Connected"
        if (n.known) return "Saved"
        if (n.security === WifiSecurityType.Open || n.security === WifiSecurityType.Owe) return "Open"
        if (needsPassword(n)) return "Password"
        if (n.security === WifiSecurityType.Wpa2Eap
                || n.security === WifiSecurityType.Wpa3SuiteB192
                || n.security === WifiSecurityType.WpaEap
                || n.security === WifiSecurityType.Leap) return "Enterprise"
        return "Locked"
    }

    function activateNetwork(n) {
        if (!n) return
        if (n.connected) {
            n.disconnect()
            return
        }
        if (canConnectWifi(n)) {
            n.connect()
            return
        }
        if (needsPassword(n)) {
            pendingNetwork = n
            pendingPassword = ""
        }
    }

    function connectWithPassword(psk) {
        const n = pendingNetwork
        if (!n || !psk) return
        n.connectWithPsk(psk)
        pendingNetwork = null
        pendingPassword = ""
    }

    function cancelPassword() {
        pendingNetwork = null
        pendingPassword = ""
    }

    function toggleNetwork(n) {
        activateNetwork(n)
    }

    function toggleWired() {
        const dev = wiredDevice
        if (!dev) return
        if (dev.connected) {
            dev.autoconnect = false
            dev.disconnect()
        } else {
            dev.autoconnect = true
            const net = dev.network ?? dev.networks?.values?.find(n => n.known) ?? null
            if (net) net.connect()
            else Quickshell.execDetached(["nmcli", "device", "connect", dev.name])
        }
    }
}
