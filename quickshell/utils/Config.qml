pragma Singleton
import Quickshell

Singleton {
    readonly property int topMargin: 5
    readonly property int reservedSpace: 26

    readonly property int hoverGrowW: 12
    readonly property int hoverGrowH: 2

    // Extra room so the spring overshoot isn't clipped by the window edge
    readonly property int overshoot: 40

    // ---- email code watcher ------------------------------------------------
    readonly property int emailWatchMinutes: 10
    readonly property int emailCodeTtlMinutes: 10
    readonly property int emailClipboardClearSeconds: 60
}
