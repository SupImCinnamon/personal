import QtQuick
import qs.utils

// Screen share in the bubble: a blue dot with a soft pulse.
Item {
    anchors.fill: parent

    Rectangle {
        anchors.centerIn: parent
        width: 20
        height: 20
        radius: 10
        color: Qt.alpha(Theme.accent, 0.3)
        SequentialAnimation on scale {
            loops: Animation.Infinite
            NumberAnimation { from: 0.8; to: 1.15; duration: 1200; easing.type: Easing.InOutSine }
            NumberAnimation { from: 1.15; to: 0.8; duration: 1200; easing.type: Easing.InOutSine }
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: 12
        height: 12
        radius: 6
        color: Theme.accent
    }
}
