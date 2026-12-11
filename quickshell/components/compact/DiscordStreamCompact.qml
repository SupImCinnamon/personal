import QtQuick
import qs.utils
import qs.components.bridges
import qs.components

// A popped-out Discord stream: LIVE, whose stream, and the call's speaking indicator
// (this view takes the call's place while a stream is popped out).
Item {
    anchors.fill: parent
    anchors.leftMargin: 8
    anchors.rightMargin: 10

    Rectangle {
        id: live
        anchors.verticalCenter: parent.verticalCenter
        width: liveText.implicitWidth + 10
        height: 16
        radius: 4
        color: Theme.red
        Text {
            id: liveText
            anchors.centerIn: parent
            text: "LIVE"
            color: Theme.textColor
            font { family: Theme.font; pixelSize: Theme.fontSize - 5; bold: true }
        }
    }

    Text {
        anchors.left: live.right
        anchors.leftMargin: 8
        anchors.right: wave.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 1
        text: DiscordBridge.popout?.name ?? ""
        elide: Text.ElideRight
        color: Theme.textColor
        font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }
    }

    Waveform {
        id: wave
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 1
        visible: DiscordBridge.call !== null
        activeA: DiscordBridge.call?.speakingThem ?? false
        activeB: DiscordBridge.call?.speakingMe ?? false
    }
}
