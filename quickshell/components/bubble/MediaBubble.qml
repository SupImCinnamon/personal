import QtQuick
import Quickshell.Widgets
import qs.modules
Item {
    anchors.fill: parent
    ClippingRectangle {
        width: parent.width - 10
        height: parent.height - 10
        radius: 16
        anchors.centerIn: parent

        Image {
            id: art
            width: parent.width
            height: parent.height
            fillMode: Image.PreserveAspectFit
            source: MMedia.player ? MMedia.player.trackArtUrl : ""
            asynchronous: true
            cache: false
            sourceSize: Qt.size(128, 128)
            smooth: true
            mipmap: true
        }
    }
}