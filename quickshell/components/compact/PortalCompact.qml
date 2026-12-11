import QtQuick
import qs.components.bridges
import qs.utils

Text {
    anchors.centerIn: parent
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    text: PortalBridge.request?.type === "screencast" ? "Choose screen" : "Choose file"
    color: Theme.textColor
    font { 
        family: Theme.font
        pixelSize: Theme.fontSize
        bold: true 
    }
}