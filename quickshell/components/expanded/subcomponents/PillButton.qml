import QtQuick
import qs.utils

// Rounded island button. `primary` fills it with `tint`.
Rectangle {
    id: btn
    property string label
    property string icon: ""          // optional SF symbol name
    property bool primary: false
    property color tint: Theme.accent
    property bool active: true
    signal clicked()

    width: Math.max(90, content.implicitWidth + 32)
    height: 34
    radius: 10
    opacity: active ? 1 : 0.4
    color: primary ? (area.containsMouse && active ? Qt.lighter(tint, 1.15) : tint)
         : (area.containsMouse ? Theme.backgroundColorTertiary : Theme.backgroundColor)
    scale: area.pressed && active ? 0.97 : 1
    Behavior on color { ColorAnimation { duration: Theme.animFast } }
    Behavior on scale { NumberAnimation { duration: 90 } }

    Row {
        id: content
        anchors.centerIn: parent
        spacing: 7
        Text {
            visible: btn.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: Icons.get(btn.icon)
            color: Theme.textColor
            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: btn.label
            color: Theme.textColor
            font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: btn.primary }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: btn.active ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (btn.active) btn.clicked()
    }
}
