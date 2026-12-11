import QtQuick
import qs.utils
import qs.components.bridges

// Collapsed "you're sharing your screen" indicator.
Item {
    id: view
    readonly property var cast: PortalBridge.activeCasts[0] ?? null
    readonly property var app: Util.appInfo(cast?.app_id ?? "")

    anchors.fill: parent
    anchors.leftMargin: 12
    anchors.rightMargin: 14

    // pulsing dot
    Rectangle {
        id: dot
        width: 8
        height: 8
        radius: 4
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.accent
        SequentialAnimation on opacity {
            loops: Animation.Infinite
            NumberAnimation { to: 0.3; duration: 1200; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: 1200; easing.type: Easing.InOutSine }
        }
        Rectangle {
            anchors.centerIn: parent
            width: 16
            height: 16
            radius: 8
            color: Qt.alpha(Theme.accent, 0.25)
            z: -1
        }
    }

    Text {
        id: name
        anchors.left: dot.right
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: view.app.name
        color: Theme.textColor
        font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true }
    }

    Row {
        anchors.right: parent.right
        anchors.left: name.right
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        layoutDirection: Qt.RightToLeft
        spacing: 6
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, parent.width - 22)
            text: view.cast?.label ?? ""
            elide: Text.ElideRight
            color: Theme.brighterBlue
            font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Icons.get(view.cast?.kind === "window" ? "macwindow" : "display")
            color: Theme.brighterBlue
            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 5 }
        }
    }
}
