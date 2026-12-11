import QtQuick
import Quickshell.Widgets
import qs.utils
import qs.components.bridges

Item {
    anchors.fill: parent
    anchors.leftMargin: 8
    Text {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.green
        text: Icons.symbols["phone.arrow.down.left.fill"]
        font.bold: true
    }

    Text {
        width: parent.width - 36
        anchors.left: parent.left
        anchors.leftMargin: 28
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideRight
        color: Theme.textColor
        text: DiscordBridge.incoming?.name ?? ""
        font.family: Theme.font
        font.bold: true
    }
}