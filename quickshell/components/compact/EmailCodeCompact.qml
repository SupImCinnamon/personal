import QtQuick
import qs.utils
import qs.modules

Item {
    anchors.fill: parent
    anchors.leftMargin: 10
    anchors.rightMargin: 10

    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: Icons.get("envelope.fill")
        color: Theme.brighterBlue
        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 2 }
    }

    Text {
        anchors.centerIn: parent
        elide: Text.ElideRight
        text: MEmailCode.hasCode ? "Email code"
            : MEmailCode.armed ? "Watching inbox…"
            : MEmailCode.state === "error" ? "Email watcher"
            : "Email code"
        color: Theme.textColor
        font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }
    }

    Text {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: MEmailCode.hasCode ? MEmailCode.maskedCode : ""
        color: Theme.textColorSecondary
        font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true; letterSpacing: 1 }
    }

    Rectangle {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: !MEmailCode.hasCode
        width: 7
        height: 7
        radius: 3.5
        color: MEmailCode.state === "error" ? Theme.red
            : MEmailCode.armed ? Theme.accent
            : Theme.textColorDisabled
    }
}
