import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.utils
import qs.components.bridges

// A popped-out Discord stream, live in the island.
//
// The bridge relays the pop-out window (a niri window cast, see window_relay.py) as
// JPEG frames over loopback HTTP while any of these views exist. Two Images take turns:
// one is shown while the other loads the next frame, so there's no flicker and no
// video player (Qt Multimedia costs ~200 MB more). The pop-out shows Discord's call
// view around the stream; `crop` (from Discord's accessibility tree) is where the
// video sits in it, and only that part is shown.
Item {
    id: view
    anchors.fill: parent
    anchors.margins: 8

    readonly property string url: DiscordBridge.previewUrl
    readonly property var crop: DiscordBridge.popout?.crop ?? [0, 0, 1, 1]
    readonly property string viewer: Math.random().toString(36).slice(2, 10)  // per screen
    property Image front: null
    property bool hasFrame: front !== null

    Component.onCompleted: DiscordBridge.previewViewers++
    Component.onDestruction: DiscordBridge.previewViewers--

    function load(img) {
        img.source = url ? url + "?c=" + viewer + "&n=" + Date.now() : ""
    }
    onUrlChanged: { front = null; if (url) load(a) }

    ClippingRectangle {
        id: screen
        anchors.fill: parent
        radius: 14
        color: "#000000"

        component Frame: Image {
            id: img
            property Image other
            // The crop of the source that fills the view, keeping its aspect.
            readonly property real srcW: implicitWidth
            readonly property real srcH: implicitHeight
            readonly property real scale: srcW > 0 && srcH > 0
                ? Math.min(screen.width / (view.crop[2] * srcW), screen.height / (view.crop[3] * srcH)) : 1
            width: srcW * scale
            height: srcH * scale
            x: (screen.width - view.crop[2] * srcW * scale) / 2 - view.crop[0] * srcW * scale
            y: (screen.height - view.crop[3] * srcH * scale) / 2 - view.crop[1] * srcH * scale
            sourceSize.width: 1280  // decode smaller than the pop-out: plenty for the island
            cache: false
            asynchronous: true
            smooth: true
            visible: view.front === img
            onStatusChanged: {
                if (status === Image.Ready) {
                    view.front = img
                    view.load(other)       // fetch the next frame behind this one
                } else if (status === Image.Error) {
                    retry.target = img
                    retry.restart()
                }
            }
        }
        Frame { id: a; other: b }
        Frame { id: b; other: a }

        Text {
            anchors.centerIn: parent
            visible: !view.hasFrame
            text: "Connecting to " + (DiscordBridge.popout?.name ?? "the stream") + "…"
            color: Theme.textColorSecondary
            font { family: Theme.font; pixelSize: Theme.fontSize - 1 }
        }

        // LIVE and whose stream
        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.margins: 10
            width: label.implicitWidth + 14
            height: 22
            radius: 6
            color: Qt.rgba(0, 0, 0, 0.55)
            Row {
                id: label
                anchors.centerIn: parent
                spacing: 6
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 7; height: 7; radius: 3.5
                    color: Theme.red
                }
                Text {
                    text: DiscordBridge.popout?.name ?? ""
                    color: Theme.textColor
                    font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            // Opens the pop-out itself.
            onClicked: if (DiscordBridge.popout)
                Quickshell.execDetached(["niri", "msg", "action", "focus-window", "--id", String(DiscordBridge.popout.windowId)])
        }
    }

    Timer {
        id: retry
        property Image target
        interval: 500
        onTriggered: if (target) view.load(target)
    }
}
