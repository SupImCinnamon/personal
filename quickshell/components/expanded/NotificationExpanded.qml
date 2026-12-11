import QtQuick
import QtQuick.Layouts
import qs.utils
import qs.modules

Item {
    anchors.fill: parent

    Column {
        width: parent.width - 32
        spacing: 15
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.topMargin: 15
        anchors.leftMargin: 15

        RowLayout {
            width: parent.width
            spacing: 15

            Image {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                fillMode: Image.PreserveAspectFit
                source: Util.notificationIcon(MNotifications.current)
                asynchronous: false
                cache: false
            }

            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: MNotifications.current ? (MNotifications.current.summary) : ""
                color: "white"
                font.bold: true
                font.family: Theme.font
            }

            Text {
                Layout.alignment: Qt.AlignTop | Qt.AlignRight
                text: MNotifications.current
                    ? MNotifications.timeLabel(MNotifications.current.time) : ""
                color: Qt.lighter(Theme.backgroundColor, 4)
                font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
            }

        }

        Text {
            width: parent.width
            elide: Text.ElideRight
            maximumLineCount: 3
            wrapMode: Text.Wrap
            text: MNotifications.current ? (MNotifications.current.body || "") : ""
            color: Theme.textColorSecondary
            font.family: Theme.font
        }

    }

}
