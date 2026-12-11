import QtQuick
import QtQuick.Layouts
import qs.utils
import qs.components.bridges
import qs.components

Item {
    anchors.fill: parent
    anchors.leftMargin: 8
    anchors.rightMargin: 10
    
    Text {
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 1
        text: Icons.symbols["phone.fill"]
        color: Theme.green
        font.family: Theme.iconFont
        font.pixelSize: Theme.fontSize
        font.bold: true
    }

    Text {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 1
        anchors.leftMargin: 25
        text: DiscordBridge.durationText
        color: Theme.green
        font.family: Theme.font
        font.pixelSize: Theme.fontSize - 2
        font.bold: true
    }

    Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 1
        spacing: 6
        
        Waveform {
            activeA: DiscordBridge.call?.speakingThem ?? false
            activeB: DiscordBridge.call?.speakingMe ?? false
        }
    }
}