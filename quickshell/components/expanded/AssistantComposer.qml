import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.utils
import qs.modules
import qs.bar

Item {
    id: root

    property bool dictating: false
    signal submitted()

    enabled: MAssistant.backendRunning
    implicitHeight: column.height

    function forceFocus() {
        input.forceActiveFocus()
    }

    function setText(t) {
        input.text = t
        input.cursorPosition = input.text.length
        input.forceActiveFocus()
    }

    function submit() {
        if (MAssistant.busy || MAssistant.loading) return
        const t = input.text
        if (!t.trim() && MAssistant.pendingAttachments.length === 0) return
        MAssistant.sendMessage(t)
        input.text = ""
        submitted()
        input.forceActiveFocus()
    }

    function attach() {
        if (fileDialog.running) return
        fileDialog.running = true
    }

    Column {
        id: column
        width: parent.width
        spacing: 7

        // ---- destructive tool confirmation -------------------------------
        Rectangle {
            visible: MAssistant.pendingConfirm !== null
            width: parent.width
            height: confirmRow.height + 16
            radius: 11
            color: Qt.alpha(Theme.red, 0.10)
            border.width: 1
            border.color: Qt.alpha(Theme.red, 0.45)

            Row {
                id: confirmRow
                x: 12
                y: 8
                width: parent.width - 24
                spacing: 10

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Icons.get("exclamationmark.triangle.fill")
                    color: Theme.red
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
                }
                Column {
                    width: parent.width - 160
                    spacing: 1
                    Text {
                        width: parent.width
                        text: MAssistant.pendingConfirm ? "Allow " + MAssistant.pendingConfirm.name + "?" : ""
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 4; bold: true }
                    }
                    Text {
                        width: parent.width
                        text: MAssistant.pendingConfirm ? MAssistant.pendingConfirm.reason : ""
                        color: Theme.textColorSecondary
                        elide: Text.ElideRight
                        font { family: Theme.font; pixelSize: Theme.fontSize - 6 }
                    }
                }
                Rectangle {
                    width: 62
                    height: 26
                    radius: 7
                    anchors.verticalCenter: parent.verticalCenter
                    color: allowArea.containsMouse ? Qt.lighter(Theme.red, 1.2) : Qt.alpha(Theme.red, 0.25)
                    border.width: 1
                    border.color: Theme.red
                    Text {
                        anchors.centerIn: parent
                        text: "Allow"
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 5; bold: true }
                    }
                    MouseArea {
                        id: allowArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: MAssistant.confirm(true)
                    }
                }
                Rectangle {
                    width: 54
                    height: 26
                    radius: 7
                    anchors.verticalCenter: parent.verticalCenter
                    color: denyArea.containsMouse ? Theme.backgroundColorSecondary : "transparent"
                    border.width: 1
                    border.color: Theme.border
                    Text {
                        anchors.centerIn: parent
                        text: "Deny"
                        color: Theme.textColorSecondary
                        font { family: Theme.font; pixelSize: Theme.fontSize - 5; bold: true }
                    }
                    MouseArea {
                        id: denyArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: MAssistant.confirm(false)
                    }
                }
            }
        }

        // ---- pending attachments ----------------------------------------
        Flow {
            width: parent.width
            spacing: 6
            visible: MAssistant.pendingAttachments.length > 0

            Repeater {
                model: MAssistant.pendingAttachments
                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    required property int index
                    readonly property string label: MAssistant.attachmentName(modelData)
                    height: 26
                    width: Math.min(parent.width, chipText.implicitWidth + 50)
                    radius: 8
                    color: Theme.accentBackground
                    border.width: 1
                    border.color: Qt.alpha(Theme.accent, 0.45)

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: Icons.get(modelData.kind === "url" ? "link" : "paperclip")
                        color: Theme.accentSecondary
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 6 }
                    }
                    Text {
                        id: chipText
                        anchors.left: parent.left
                        anchors.leftMargin: 24
                        anchors.right: parent.right
                        anchors.rightMargin: 26
                        anchors.verticalCenter: parent.verticalCenter
                        text: chip.label
                        elide: Text.ElideMiddle
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 6 }
                    }
                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: Icons.get("xmark")
                        color: chipArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 7 }
                        MouseArea {
                            id: chipArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: MAssistant.removeAttachment(chip.index)
                        }
                    }
                }
            }
        }

        // ---- composer ----------------------------------------------------
        Rectangle {
            id: box
            width: parent.width
            height: Math.min(118, Math.max(46, input.contentHeight + 20))
            radius: 14
            color: Theme.backgroundColor
            border.width: input.activeFocus ? 1 : 0
            border.color: Qt.lighter(Theme.accentBackground, 3)

            Behavior on height { NumberAnimation { duration: 90 } }

            Text {
                id: attachButton
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 13
                text: Icons.get("paperclip")
                color: attachArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 3 }
                MouseArea {
                    id: attachArea
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.attach()
                }
            }

            TextArea {
                id: input
                anchors.left: attachButton.right
                anchors.leftMargin: 12
                anchors.right: actions.left
                anchors.rightMargin: 8
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                topPadding: 12
                bottomPadding: 10
                leftPadding: 0
                rightPadding: 0
                placeholderText: MAssistant.phase === "stopped" ? "Assistant stopped"
                    : MAssistant.loading ? "Waking up…"
                    : MAssistant.phase === "error" ? "Assistant offline"
                    : MAssistant.busy ? "Working… Esc to stop"
                    : MAssistant.voiceActive ? "Speak or type…"
                    : "Message " + MAssistant.generalName + "…"
                placeholderTextColor: Qt.alpha(Theme.textColor, 0.45)
                color: Theme.textColor
                font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                wrapMode: TextArea.Wrap
                selectByMouse: true
                background: null
                enabled: !MAssistant.loading && MAssistant.phase !== "error"

                Keys.onPressed: event => {
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                            && !(event.modifiers & Qt.ShiftModifier)) {
                        root.submit()
                        event.accepted = true
                    } else if (event.key === Qt.Key_Escape) {
                        if (MAssistant.busy) MAssistant.stop()
                        else if (input.text !== "") input.text = ""
                        else Island.close("assistant")
                        event.accepted = true
                    }
                }
            }

            Row {
                id: actions
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6
                spacing: 3
                height: 34

                // dictation
                Rectangle {
                    width: 30
                    height: 30
                    radius: 15
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.dictating ? Qt.alpha(Theme.red, 0.25)
                         : micArea.containsMouse ? Theme.backgroundColorSecondary : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: root.dictating ? Icons.get("waveform.slash") : Icons.get("waveform.badge.microphone")
                        color: root.dictating ? Theme.red : Theme.textColorSecondary
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
                    }

                    MouseArea {
                        id: micArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        enabled: !MAssistant.busy && !MAssistant.loading
                        onPressed: {
                            root.dictating = true
                            MAssistant.startPTT(true)
                        }
                        onReleased: {
                            root.dictating = false
                            MAssistant.stopPTT()
                        }
                        onCanceled: {
                            root.dictating = false
                            MAssistant.stopPTT()
                        }
                    }
                }

                // deep thinking toggle
                Rectangle {
                    width: 30
                    height: 30
                    radius: 15
                    anchors.verticalCenter: parent.verticalCenter
                    color: MAssistant.deepThink ? Theme.accentBackground
                         : thinkArea.containsMouse ? Theme.backgroundColorSecondary : "transparent"
                    border.width: MAssistant.deepThink ? 1 : 0
                    border.color: Qt.alpha(Theme.accent, 0.5)

                    Text {
                        anchors.centerIn: parent
                        text: Icons.get("brain.head.profile")
                        color: MAssistant.deepThink ? Theme.brighterBlue : Theme.textColorSecondary
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 5 }
                    }

                    MouseArea {
                        id: thinkArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: MAssistant.deepThink = !MAssistant.deepThink
                    }
                }

                // send / stop
                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    anchors.verticalCenter: parent.verticalCenter
                    color: MAssistant.busy ? Qt.alpha(Theme.red, 0.22)
                         : (input.text.trim() !== "" || MAssistant.pendingAttachments.length > 0)
                            ? Theme.accent : Qt.alpha(Theme.textColor, 0.10)
                    border.width: 1
                    border.color: MAssistant.busy ? Qt.alpha(Theme.red, 0.6)
                        : (input.text.trim() !== "" || MAssistant.pendingAttachments.length > 0)
                            ? Theme.accent : Theme.border

                    Text {
                        anchors.centerIn: parent
                        text: MAssistant.busy ? Icons.get("stop.fill") : Icons.get("arrow.up")
                        color: Theme.textColor
                        font { family: Theme.iconFont; pixelSize: MAssistant.busy ? Theme.fontSize - 3 : Theme.fontSize - 4 }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (MAssistant.busy) MAssistant.stop()
                            else root.submit()
                        }
                    }
                }
            }
        }

        // ---- hint --------------------------------------------------------
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignRight
            text: MAssistant.voiceActive ? "Voice mode · Esc to stop"
                : MAssistant.busy ? "Esc to interrupt"
                : "Enter to send · Shift+Enter newline"
            color: Theme.textColorDisabled
            font { family: Theme.font; pixelSize: Theme.fontSize - 7 }
        }
    }

    Connections {
        target: MAssistant
        function onDictationReceived(text) {
            input.text = (input.text ? input.text + " " : "") + text
            input.cursorPosition = input.text.length
            input.forceActiveFocus()
        }
    }

    Process {
        id: fileDialog
        command: ["zenity", "--file-selection", "--multiple", "--separator", "\n",
                  "--title", "Attach files"]
        stdout: StdioCollector {
            onStreamFinished: {
                const paths = text.split("\n").map(x => x.trim()).filter(x => x !== "")
                if (paths.length > 0) {
                    const urls = paths.map(p => "file://" + encodeURI(p))
                    MAssistant.addAttachments(urls, "")
                }
            }
        }
        onExited: (code, status) => {
            if (code !== 0 && code !== 1)
                MAssistant.toast("error", "Could not open the file picker.")
        }
    }
}
