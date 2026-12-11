import QtQuick
import qs.utils
import qs.modules

Item {
    anchors.fill: parent

    readonly property bool video: MDragDrop.downloading || MDragDrop.kind === "video"

    Item {
        anchors.fill: parent
        anchors.leftMargin: 10
        visible: parent.video

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: MDragDrop.downloading ? Icons.cog : Icons.youtubeDownload
            color: Theme.textColor
            font.bold: true
            font.family: Theme.iconFont
            font.pixelSize: Theme.fontSize
        }

        Text {
            anchors.centerIn: parent
            text: MDragDrop.downloading ? "Downloading..." : "Drop to download"
            color: Theme.textColor
            font.bold: true
            font.family: Theme.font
            font.pixelSize: Theme.fontSize
        }
    }
}
