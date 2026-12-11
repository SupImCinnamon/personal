import QtQuick
import qs.utils
import qs.modules

Item {
    id: root
    anchors.fill: parent

    readonly property bool active: MAssistant.loading || MAssistant.busy || MAssistant.phase === "error"
    readonly property string label: MAssistant.phase === "loading" ? "Waking up…"
        : MAssistant.phase === "thinking" ? "Thinking…"
        : MAssistant.phase === "tool" ? "Working…"
        : MAssistant.phase === "specialist" ? MAssistant.specialistName + "…"
        : MAssistant.phase === "speaking" ? "Speaking…"
        : MAssistant.phase === "listening" ? "Listening…"
        : MAssistant.phase === "transcribing" ? "Listening…"
        : MAssistant.phase === "ingesting" ? "Reading…"
        : MAssistant.phase === "error" ? "Offline"
        : ""

    Row {
        anchors.centerIn: parent
        spacing: 6

        Text {
            visible: root.active
            anchors.verticalCenter: parent.verticalCenter
            text: Icons.get(MAssistant.phase === "error" ? "exclamationmark.triangle.fill" : "sparkles")
            color: MAssistant.phase === "error" ? Theme.red : Theme.brighterBlue
            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 6 }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.active ? root.label : Qt.formatTime(Time.date, "hh:mm")
            color: MAssistant.phase === "error" ? Theme.red : Theme.textColor
            font { family: Theme.font; pixelSize: Theme.fontSize; bold: true }
        }
    }
}
