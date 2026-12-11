import QtQuick
import qs.utils

Rectangle {
    id: button

    property string label: ""
    property string icon: ""
    property bool accent: false
    property bool danger: false
    property bool enabled: true
    signal clicked()

    width: label !== "" ? implicitWidth : 36
    height: 36
    implicitWidth: (icon !== "" ? 20 : 0) + (label !== "" ? 8 + labelText.implicitWidth : 0) + 24
    radius: 10
    opacity: enabled ? 1 : 0.45

    color: !enabled ? Theme.backgroundColor
        : danger && area.containsMouse ? Qt.alpha(Theme.red, 0.16)
        : accent ? Theme.accent
        : area.containsMouse ? Theme.backgroundColorTertiary
        : Theme.backgroundColorSecondary
    border.width: accent ? 0 : 1
    border.color: danger ? Qt.alpha(Theme.red, 0.45) : Theme.border

    Behavior on color { ColorAnimation { duration: Theme.animFast } }

    Row {
        anchors.centerIn: parent
        spacing: 8

        Text {
            visible: button.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: button.icon
            color: button.accent ? Theme.textColor
                : button.danger ? Theme.red
                : Theme.textColor
            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 3 }
        }

        Text {
            id: labelText
            visible: button.label !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: button.label
            color: button.accent ? Theme.textColor : Theme.textColor
            font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        enabled: button.enabled
        hoverEnabled: true
        cursorShape: button.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: button.clicked()
    }
}
