import QtQuick
import qs.utils

Item {
    anchors.fill: parent
    Column {
        anchors.centerIn: parent
        spacing: 2
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(Time.date, "hh:mm:ss")
            color: Theme.textColor
            font { family: Theme.font; pixelSize: Theme.fontSizeBig; bold: true }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDate(Time.date, "dddd, d MMMM yyyy")
            color: Theme.textColorSecondary
            font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
        }
    }
}