import QtQuick
import qs.utils

Item {
    anchors.fill: parent

    Text {
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: Icons.get("list.clipboard.fill")
        color: Theme.textColor
        font { family: Theme.iconFont; pixelSize: Theme.fontSize }
    }

    Text {
        anchors.centerIn: parent
        text: "Clipboard"
        color: Theme.textColor
        font { family: Theme.font; pixelSize: Theme.fontSize; bold: true }
    }
}
