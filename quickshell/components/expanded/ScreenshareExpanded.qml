import QtQuick
import qs.utils
import qs.components.bridges
import qs.components.expanded.subcomponents

// Expanded screen share indicator: who, what, and a stop button.
Item {
    id: view
    readonly property var cast: PortalBridge.activeCasts[0] ?? null
    readonly property var app: Util.appInfo(cast?.app_id ?? "")

    anchors.fill: parent
    anchors.margins: 18

    Image {
        id: icon
        width: 44
        height: 44
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        source: view.app.icon
        sourceSize: Qt.size(88, 88)
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true

        // live badge
        Rectangle {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: -3
            width: 16
            height: 16
            radius: 8
            color: Theme.pillColor
            Rectangle {
                anchors.centerIn: parent
                width: 10
                height: 10
                radius: 5
                color: Theme.accent
                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.35; duration: 1200; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 1200; easing.type: Easing.InOutSine }
                }
            }
        }
    }

    Column {
        anchors.left: icon.right
        anchors.leftMargin: 14
        anchors.right: stop.left
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3
        Text {
            width: parent.width
            text: view.app.name + " is sharing"
                + (PortalBridge.activeCasts.length > 1 ? "  +" + (PortalBridge.activeCasts.length - 1) : "")
            elide: Text.ElideRight
            color: Theme.textColor
            font { family: Theme.font; pixelSize: Theme.fontSize - 1; bold: true }
        }
        Row {
            width: parent.width
            spacing: 6
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Icons.get(view.cast?.kind === "window" ? "macwindow" : "display")
                color: Theme.brighterBlue
                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 5 }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 22
                text: view.cast?.label ?? ""
                elide: Text.ElideRight
                color: Theme.brighterBlue
                font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
            }
        }
    }

    PillButton {
        id: stop
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        primary: true
        tint: Theme.red
        icon: "stop.fill"
        label: "Stop"
        onClicked: if (view.cast) PortalBridge.stopCast(view.cast.id)
    }
}
