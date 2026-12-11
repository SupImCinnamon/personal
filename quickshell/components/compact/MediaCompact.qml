import QtQuick
import Quickshell.Widgets
import qs.modules

Item {
    anchors.fill: parent

    ClippingRectangle {
        width: 20
        height: 20
        radius: 4
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter

        Image {
            id: art
            width: 20
            height: 20
            fillMode: Image.PreserveAspectCrop
            source: MMedia.player ? MMedia.player.trackArtUrl : ""
            asynchronous: true
            cache: false
            sourceSize: Qt.size(40, 40)
            smooth: true
            mipmap: true
        }

    }

    Row {
        id: bars

        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        height: 20
        spacing: 2

        Repeater {
            model: MMedia.barCount

            Item {
                id: bar

                required property int index
                readonly property real level: MMedia.levels[index] || 0

                width: 2
                height: bars.height

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: Math.max(width, bar.height * bar.level)
                    radius: width / 2
                    color: MMedia.accent

                    Behavior on color {
                        ColorAnimation {
                            duration: 300
                        }
                    }

                    Behavior on height {
                        NumberAnimation {
                            duration: 50
                            easing.type: Easing.OutQuad
                        }
                    }
                }
            }
        }
    }
}
