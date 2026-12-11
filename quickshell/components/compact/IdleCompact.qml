import QtQuick
import qs.utils

Item {
    anchors.fill: parent
    Text {
        anchors.centerIn: parent
        text: Qt.formatTime(Time.date, "hh:mm")
        color: Theme.textColor
        font { family: Theme.font; pixelSize: Theme.fontSize; bold: true; }
    }

}