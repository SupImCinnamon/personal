import QtQuick
import qs.utils

// The code card is shared by the normal island view (always masked) and the
// secure overlay (revealed).  It never shows a code unless the caller passes
// one in and sets revealed.
Rectangle {
    id: card

    property string displayCode: ""
    property bool revealed: false
    property string label: ""
    property bool warning: false

    radius: 14
    color: Theme.backgroundColorSecondary
    border.width: 1
    border.color: card.warning ? Theme.red
        : card.revealed ? Qt.lighter(Theme.accent, 1.25)
        : Theme.border
    clip: true

    Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

    Text {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -7
        text: card.revealed && card.displayCode !== "" ? card.displayCode : "••• •••"
        textFormat: Text.PlainText
        color: card.revealed ? Theme.textColor : Theme.textColorDisabled
        font {
            family: Theme.font
            pixelSize: 34
            bold: true
            letterSpacing: 3
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        text: card.label
        color: card.warning ? Theme.red : Theme.textColorSecondary
        font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
    }
}
