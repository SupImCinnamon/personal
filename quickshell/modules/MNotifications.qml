pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import qs.utils

Singleton {
    id: root

    property bool muted: true

    // The notification currently popped up in the island, or null.
    property var current: null

    // Bumped every 30s so relative labels ("now", "5m") stay fresh.
    property int clockTick: 0

    Timer {
        interval: 30000
        repeat: true
        running: true
        onTriggered: root.clockTick++
    }

    function timeLabel(ms) {
        root.clockTick   // dependency for relative labels
        if (!ms) return ""
        const diff = Date.now() - ms
        if (diff < 60000) return "now"
        if (diff < 3600000) return Math.floor(diff / 60000) + "m"
        const d = new Date(ms)
        const now = new Date()
        if (d.toDateString() === now.toDateString()) return Qt.formatDateTime(d, "HH:mm")
        const yesterday = new Date(now.getTime())
        yesterday.setDate(yesterday.getDate() - 1)
        if (d.toDateString() === yesterday.toDateString()) return "Yesterday"
        return Qt.formatDate(d, "d MMM")
    }

    // { notif, appName, summary, body, time }
    readonly property alias history: historyModel
    ListModel { id: historyModel }

    function clearCurrent() {
        current = null
    }

    function dismiss(index) {
        if (index < 0 || index >= historyModel.count) return
        historyModel.get(index).notif?.dismiss()
        historyModel.remove(index)
    }

    function clearAll() {
        for (let i = 0; i < historyModel.count; i++)
            historyModel.get(i).notif?.dismiss()
        historyModel.clear()
    }

    NotificationServer {
        actionsSupported: true
        imageSupported: true
        bodySupported: true
        bodyImagesSupported: true

        onNotification: n => {
            n.tracked = true
            if (!root.muted) {
                root.current = {
                    appName: n.appName,
                    image: n.image,
                    desktopEntry: n.desktopEntry,
                    icon: n.appIcon,
                    summary: n.summary,
                    body: n.body,
                    time: Time.date.getTime()
                }
            }
            historyModel.insert(0, {
                notif: n,
                appName: n.appName,
                summary: n.summary,
                body: n.body,
                time: Time.date.getTime()
            })
        }
    }
}
