pragma Singleton
import QtQuick
import Quickshell
import qs.utils
import qs.modules
import qs.components.bridges

// The island's state. Both screens render this same state, so they mirror.
//
// ADDING AN ACTIVITY
//   1. Add an entry to `registry` (order = priority, first wins).
//   2. Create components/compact/<Id>Compact.qml and components/expanded/<Id>Expanded.qml
//      (and components/bubble/<Id>Bubble.qml if `bubble: true`), where <Id> is the id
//      with its first letter capitalised.
//
// Registry fields:
//   id          activity name
//   compact     pill size when collapsed
//   expanded    pill size when expanded
//   active()    whether the activity is currently happening
//   autoExpand  bool or function; whether the island should expand when this
//               activity becomes the primary one (default false)
//   bubble      can show as the little bubble next to the pill (default false)
//   bubbleRank  which bubble-capable activity gets the bubble first (lower wins,
//               default 0; ties go by registry order)
//   outline     colour for the pill's border when this activity is active but
//               neither the pill nor the bubble has room for it
//
// Views may optionally expose `extraWidth` / `extraHeight` to grow the pill, and
// `dragMoved(src, x, y)` / `dragLeft()` / `dropped(src, x, y, urls)` to receive drags.
Singleton {
    id: root

    property bool expanded: false
    property bool bubbleExpanded: false   // pill is showing the secondary activity's expanded view
    property bool hovered: false
    property bool pinned: false           // keep the island on the overlay layer
    property bool shaking: false          // mouse is being shaken while dragging (QuickActions)

    // User-opened panels. Only one can be open at a time.
    property string panel: ""             // "" | controlCenter | appLauncher | assistant

    readonly property var registry: [
        { id: "controlCenter", compact: Qt.size(150, 30), expanded: Qt.size(965, 760),
          active: () => root.panel === "controlCenter", autoExpand: true },
        { id: "appLauncher",   compact: Qt.size(150, 30), expanded: Qt.size(600, 418),
          active: () => root.panel === "appLauncher", autoExpand: true },
        { id: "clipboard",     compact: Qt.size(150, 30), expanded: Qt.size(600, 340),
          active: () => root.panel === "clipboard", autoExpand: true },
        { id: "vault",         compact: Qt.size(150, 30), expanded: Qt.size(560, 380),
          active: () => root.panel === "vault", autoExpand: true },
        { id: "assistant",     compact: Qt.size(150, 30), expanded: Qt.size(965, 760),
          active: () => root.panel === "assistant" || MAssistant.busy,
          autoExpand: () => root.panel === "assistant" },
        { id: "portal",        compact: Qt.size(150, 30), expanded: Qt.size(560, 210),
          active: () => PortalBridge.request !== null || MFileChooser.local, autoExpand: true },
        { id: "songrec",       compact: Qt.size(275, 60), expanded: Qt.size(350, 120),
          active: () => SongrecBridge.state !== "idle", autoExpand: () => SongrecBridge.finished },
        { id: "dragDrop",      compact: Qt.size(230, 30), expanded: Qt.size(565, 170),
          active: () => MDragDrop.active, autoExpand: () => MDragDrop.dragging && MDragDrop.kind === "file" },
        { id: "incomingCall",  compact: Qt.size(200, 30), expanded: Qt.size(350, 65),
          active: () => DiscordBridge.incoming !== null, autoExpand: true },
        { id: "notification",  compact: Qt.size(200, 30), expanded: Qt.size(420, 150),
          active: () => MNotifications.current !== null },
        { id: "discordStream", compact: Qt.size(200, 30), expanded: Qt.size(560, 330),
          active: () => DiscordBridge.popout !== null },
        { id: "call",          compact: Qt.size(200, 30), expanded: Qt.size(346, 150),
          active: () => DiscordBridge.call !== null },
        { id: "emailCode",     compact: Qt.size(240, 30), expanded: Qt.size(520, 340),
          active: () => root.panel === "emailCode" || MEmailCode.hasCode || MEmailCode.state === "error",
          autoExpand: true, bubble: true, bubbleRank: 0 },
        { id: "screenshare",   compact: Qt.size(250, 30), expanded: Qt.size(400, 120),
          active: () => PortalBridge.activeCasts.length > 0, bubble: true, bubbleRank: 1, outline: Theme.accent },
        { id: "media",         compact: Qt.size(150, 30), expanded: Qt.size(420, 185),
          active: () => MMedia.player !== null, bubble: true },
        { id: "idle",          compact: Qt.size(110, 30), expanded: Qt.size(420, 120),
          active: () => true },
    ]

    // Largest expanded size of any activity, used to size the windows.
    readonly property size maxSize: Qt.size(Math.max(...registry.map(a => a.expanded.width)),
                                            Math.max(...registry.map(a => a.expanded.height)))

    function spec(id) {
        return registry.find(a => a.id === id) ?? null
    }

    // Active activity ids, highest priority first. Always ends with "idle".
    readonly property var activities: registry.filter(a => a.active()).map(a => a.id)

    readonly property string primary: activities[0]
    // Shown in the bubble: the best-ranked bubble-capable activity after the primary.
    readonly property string secondary: activities.slice(1)
        .filter(id => spec(id).bubble)
        .sort((a, b) => (spec(a).bubbleRank ?? 0) - (spec(b).bubbleRank ?? 0))[0] ?? ""

    // Third slot: an active activity with an `outline` that got neither the pill
    // nor the bubble tints the pill's border.
    readonly property color outline: {
        const id = activities.find(id => id !== shownPrimary && id !== secondary && spec(id).outline)
        return id ? spec(id).outline : "transparent"
    }
    // The pill's own activity (the bubble's when its view is open in the pill).
    readonly property string shownPrimary: bubbleExpanded && secondary ? secondary : primary

    // What the pill is actually showing right now.
    readonly property string shown: bubbleExpanded && secondary ? secondary : primary
    readonly property bool showExpanded: expanded || (bubbleExpanded && secondary !== "")
    readonly property size size: showExpanded ? spec(shown).expanded : spec(shown).compact

    // ---- actions ----------------------------------------------------------

    function open(id) {
        panel = id
        expanded = true
    }

    function close(id) {
        if (panel !== id) return
        panel = ""
        expanded = false
    }

    function toggle(id) {
        if (panel === id) close(id)
        else open(id)
    }

    // Left click on the pill.
    function click() {
        if (panel !== "") {
            close(panel)
            return
        }
        bubbleExpanded = false
        expanded = !expanded
    }

    // Left click on the bubble.
    function clickBubble() {
        panel = ""
        bubbleExpanded = true
        expanded = true
    }

    // ---- automatic behaviour ----------------------------------------------

    // Whenever a different activity takes over, expand or collapse to suit it.
    onPrimaryChanged: {
        const auto = spec(primary).autoExpand
        expanded = typeof auto === "function" ? auto() : !!auto
    }

    onExpandedChanged: if (!expanded) bubbleExpanded = false

    // While the media view is open, poll the position every frame.
    Binding {
        target: MMedia
        property: "precisePosition"
        value: root.expanded && root.shown === "media"
    }

    Connections {
        target: SongrecBridge
        function onFinishedChanged() {
            if (root.primary === "songrec") root.expanded = SongrecBridge.finished
        }
    }

    // Notification popups go away on their own unless you're looking at them.
    Timer {
        id: notificationTimer
        interval: 3250
        running: MNotifications.current !== null && !root.hovered && !root.expanded
        onTriggered: MNotifications.clearCurrent()
    }

    // A new notification replacing the current one gets its full time on screen.
    Connections {
        target: MNotifications
        function onCurrentChanged() {
            if (notificationTimer.running) notificationTimer.restart()
        }
    }

    // Song recognition results too.
    Timer {
        interval: 5000
        running: SongrecBridge.finished && !root.hovered
        onTriggered: SongrecBridge.dismiss()
    }

    // ---- email code -------------------------------------------------------

    // The browser extension arms the watcher and briefly shows the waiting
    // view.  Collapse it after a few seconds so it does not sit on top of the
    // user's browser while they are typing.
    Timer {
        id: emailWatchingCollapse
        interval: 6000
        running: root.expanded && root.shown === "emailCode"
            && MEmailCode.armed && !MEmailCode.hasCode && !root.hovered
        onTriggered: {
            if (root.panel === "emailCode") root.close("emailCode")
            else root.expanded = false
        }
    }

    // Once the code is on screen, keep the expanded view around long enough to
    // read the sender, then fall back to the masked compact pill.
    Timer {
        id: emailCodeCollapse
        interval: 9000
        running: root.expanded && root.shown === "emailCode"
            && MEmailCode.hasCode && !MEmailCode.revealed && !root.hovered
        onTriggered: {
            // Clear the panel too, so the next click on the compact pill
            // expands the code instead of only closing the hidden panel.
            if (root.panel === "emailCode") root.close("emailCode")
            else root.expanded = false
        }
    }

    Timer {
        id: emailCloseTimer
        interval: 4000
        onTriggered: {
            if (!MEmailCode.hasCode && root.panel === "emailCode")
                root.close("emailCode")
        }
    }

    Connections {
        target: MEmailCode

        function onHasCodeChanged() {
            if (!MEmailCode.hasCode) return
            emailWatchingCollapse.stop()
            if (root.panel === "emailCode" && root.primary === "emailCode")
                root.expanded = true
        }

        function onWatchEnded() {
            if (root.panel === "emailCode" && !MEmailCode.hasCode)
                emailCloseTimer.start()
        }

        function onStateChanged() {
            if (MEmailCode.state === "timeout" && root.panel === "emailCode")
                emailCloseTimer.start()
            if (MEmailCode.state === "error" && root.primary === "emailCode")
                root.expanded = true
        }
    }
}
