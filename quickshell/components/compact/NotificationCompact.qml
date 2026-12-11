import QtQuick
import QtQuick.Layouts
import qs.utils
import qs.modules

Item {
    anchors.fill: parent
    anchors.leftMargin: 10
    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: MNotifications.current ? Icons.bell : ""
        color: "white"
        font.bold: true
        font.family: Theme.iconFont
    }

    Text {
        anchors.centerIn: parent
        text: MNotifications.current ? Util.capitalize(MNotifications.current.appName) : ""
        color: "white"
        font.bold: true
        font.family: Theme.font
    }
}