import QtQuick
import qs.utils
import qs.modules

Item {
    anchors.fill: parent

    Text {
        anchors.centerIn: parent
        text: Icons.get("envelope.fill")
        color: MEmailCode.state === "error" ? Theme.red
            : MEmailCode.hasCode ? Theme.green : Theme.brighterBlue
        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 2 }
    }

    Rectangle {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 5
        anchors.bottomMargin: 5
        width: 7
        height: 7
        radius: 3.5
        visible: MEmailCode.hasCode
        color: Theme.green
    }
}
