import QtQuick
import qs.utils
import qs.modules

Item {
    anchors.fill: parent

    Text {
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: Icons.get(MVault.locked ? "lock.fill" : "lock.open.fill")
        color: Theme.textColor
        font { family: Theme.iconFont; pixelSize: Theme.fontSize }
    }

    Text {
        anchors.centerIn: parent
        text: "Vault"
        color: Theme.textColor
        font { family: Theme.font; pixelSize: Theme.fontSize; bold: true }
    }
}
