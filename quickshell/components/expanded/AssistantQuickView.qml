import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.utils
import qs.modules
import qs.bar

Item {
    id: root

    enabled: MAssistant.backendRunning

    function submit() {
        if (MAssistant.quickBusy || MAssistant.loading) return
        const t = input.text
        if (!t.trim() && MAssistant.pendingAttachments.length === 0) return
        MAssistant.sendMessage(t)
        if (MAssistant.quickBusy) input.text = ""
        input.forceActiveFocus()
    }

    function forceFocus() {
        input.forceActiveFocus()
    }

    readonly property real resultsHeight: results.contentHeight

    function attach() {
        if (fileDialog.running) return
        fileDialog.running = true
    }

    Column {
        anchors.fill: parent
        spacing: 6

        // ---- destructive tool confirmation -------------------------------
        Rectangle {
            visible: MAssistant.pendingConfirm !== null
            width: parent.width
            height: visible ? 40 : 0
            radius: 9
            color: Qt.alpha(Theme.red, 0.10)
            border.width: 1
            border.color: Qt.alpha(Theme.red, 0.45)

            Row {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Icons.get("exclamationmark.triangle.fill")
                    color: Theme.red
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 6 }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 150
                    text: MAssistant.pendingConfirm ? MAssistant.pendingConfirm.reason : ""
                    elide: Text.ElideRight
                    color: Theme.textColor
                    font { family: Theme.font; pixelSize: Theme.fontSize - 7 }
                }
                Rectangle {
                    width: 54
                    height: 24
                    radius: 7
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.alpha(Theme.red, 0.25)
                    border.width: 1
                    border.color: Theme.red
                    Text {
                        anchors.centerIn: parent
                        text: "Allow"
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 7; bold: true }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: MAssistant.confirm(true)
                    }
                }
                Rectangle {
                    width: 48
                    height: 24
                    radius: 7
                    anchors.verticalCenter: parent.verticalCenter
                    color: "transparent"
                    border.width: 1
                    border.color: Theme.border
                    Text {
                        anchors.centerIn: parent
                        text: "Deny"
                        color: Theme.textColorSecondary
                        font { family: Theme.font; pixelSize: Theme.fontSize - 7; bold: true }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: MAssistant.confirm(false)
                    }
                }
            }
        }

        // ---- input -------------------------------------------------------
        Rectangle {
            width: parent.width
            height: 42
            radius: 13
            color: Theme.backgroundColor
            border.width: input.activeFocus ? 1 : 0
            border.color: Qt.alpha(Theme.accent, 0.5)

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 13
                anchors.verticalCenter: parent.verticalCenter
                text: Icons.get("sparkles")
                color: Theme.brighterBlue
                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
            }

            TextField {
                id: input
                anchors.left: parent.left
                anchors.leftMargin: 34
                anchors.right: actions.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                height: 38
                placeholderText: MAssistant.phase === "stopped" ? "Assistant stopped"
                    : MAssistant.quickBusy ? "Working… Esc to stop"
                    : "Quick command…"
                placeholderTextColor: Qt.alpha(Theme.textColor, 0.45)
                color: Theme.textColor
                font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                selectByMouse: true
                background: null
                enabled: !MAssistant.loading

                onAccepted: {
                    if (MAssistant.quickBusy) MAssistant.stop()
                    else root.submit()
                }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        if (MAssistant.quickBusy) MAssistant.stop()
                        else if (input.text !== "") input.text = ""
                        else Island.close("assistant")
                        event.accepted = true
                    }
                }
            }

            Row {
                id: actions
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                height: 32

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28
                    horizontalAlignment: Text.AlignHCenter
                    text: Icons.get("paperclip")
                    color: attachArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 5 }
                    MouseArea {
                        id: attachArea
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.attach()
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28
                    horizontalAlignment: Text.AlignHCenter
                    text: dictating ? Icons.get("waveform.slash") : Icons.get("waveform.badge.microphone")
                    color: dictating ? Theme.red : micArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 5 }
                    property bool dictating: false
                    MouseArea {
                        id: micArea
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        enabled: !MAssistant.quickBusy && !MAssistant.loading
                        onPressed: {
                            parent.dictating = true
                            MAssistant.startPTT(true)
                        }
                        onReleased: {
                            parent.dictating = false
                            MAssistant.stopPTT()
                        }
                        onCanceled: {
                            parent.dictating = false
                            MAssistant.stopPTT()
                        }
                    }
                }

                Rectangle {
                    width: 32
                    height: 32
                    radius: 16
                    anchors.verticalCenter: parent.verticalCenter
                    color: MAssistant.quickBusy ? Qt.alpha(Theme.red, 0.22)
                         : (input.text.trim() !== "" || MAssistant.pendingAttachments.length > 0)
                            ? Theme.accent : Qt.alpha(Theme.textColor, 0.10)
                    border.width: 1
                    border.color: MAssistant.quickBusy ? Qt.alpha(Theme.red, 0.6) : Theme.border

                    Text {
                        anchors.centerIn: parent
                        text: MAssistant.quickBusy ? Icons.get("stop.fill") : Icons.get("arrow.up")
                        color: Theme.textColor
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 5 }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (MAssistant.quickBusy) MAssistant.stop()
                            else root.submit()
                        }
                    }
                }
            }
        }

        // ---- pending attachments ----------------------------------------
        Flow {
            width: parent.width
            spacing: 6
            visible: MAssistant.pendingAttachments.length > 0
            height: visible ? implicitHeight : 0
            Repeater {
                model: MAssistant.pendingAttachments
                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    required property int index
                    height: 24
                    width: Math.min(parent.width, chipText.implicitWidth + 46)
                    radius: 7
                    color: Theme.accentBackground
                    border.width: 1
                    border.color: Qt.alpha(Theme.accent, 0.4)

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 7
                        anchors.verticalCenter: parent.verticalCenter
                        text: Icons.get(modelData.kind === "url" ? "link" : "paperclip")
                        color: Theme.accentSecondary
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 7 }
                    }
                    Text {
                        id: chipText
                        anchors.left: parent.left
                        anchors.leftMargin: 22
                        anchors.right: parent.right
                        anchors.rightMargin: 22
                        anchors.verticalCenter: parent.verticalCenter
                        text: MAssistant.attachmentName(modelData)
                        elide: Text.ElideMiddle
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 7 }
                    }
                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 7
                        anchors.verticalCenter: parent.verticalCenter
                        text: Icons.get("xmark")
                        color: chipArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 8 }
                        MouseArea {
                            id: chipArea
                            anchors.fill: parent
                            anchors.margins: -5
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: MAssistant.removeAttachment(chip.index)
                        }
                    }
                }
            }
        }

        // ---- results -----------------------------------------------------
        ListView {
            id: results
            width: parent.width
            height: visible ? Math.max(0, parent.height - y - footer.height - 2) : 0
            clip: true
            spacing: 5
            model: MAssistant.quickMessages
            boundsBehavior: Flickable.StopAtBounds
            visible: count > 0

            onCountChanged: Qt.callLater(positionViewAtEnd)
            onContentHeightChanged: Qt.callLater(positionViewAtEnd)

            delegate: Item {
                id: row
                required property string id
                required property string role
                required property string speaker
                required property string text
                required property string status
                required property string name
                required property string argsJson
                required property string result
                width: results.width
                height: rowContent.height

                Item {
                    id: rowContent
                    width: parent.width
                    height: row.role === "user" ? userText.implicitHeight + 6
                          : row.role === "tool" ? 20
                          : row.role === "error" ? errorText.implicitHeight + 6
                          : Math.max(20, answerText.implicitHeight + 4)

                    Text {
                        id: userText
                        visible: row.role === "user"
                        anchors.right: parent.right
                        width: Math.min(parent.width * 0.85, implicitWidth)
                        text: row.text
                        horizontalAlignment: Text.AlignRight
                        wrapMode: Text.Wrap
                        color: Theme.textColorSecondary
                        font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                    }

                    Text {
                        id: answerText
                        visible: row.role === "assistant"
                        width: parent.width
                        text: row.status === "streaming"
                            ? row.text + (row.text !== "" ? " ▍" : "Thinking…")
                            : row.text
                        textFormat: row.status === "streaming" ? Text.PlainText : Text.MarkdownText
                        wrapMode: Text.Wrap
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                        lineHeight: 1.12
                        lineHeightMode: Text.ProportionalHeight
                        onLinkActivated: link => Qt.openUrlExternally(link)
                    }

                    Row {
                        visible: row.role === "tool"
                        spacing: 6
                        Text {
                            text: Icons.get("wrench.and.screwdriver")
                            color: Theme.accentSecondary
                            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 8 }
                        }
                        Text {
                            text: {
                                const map = { run_shell: "Shell", list_dir: "Folder", web_search: "Web Search",
                                              fetch_url: "Page", read_file: "File", get_datetime: "Time" }
                                return (map[row.name] || row.name) + (row.status === "running" ? "…" : " · done")
                            }
                            color: Theme.textColorDisabled
                            font { family: Theme.font; pixelSize: Theme.fontSize - 7 }
                        }
                    }

                    Text {
                        id: errorText
                        visible: row.role === "error"
                        width: parent.width
                        text: row.text
                        wrapMode: Text.Wrap
                        color: Theme.red
                        font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                    }
                }
            }
        }

        // ---- footer ------------------------------------------------------
        Row {
            id: footer
            width: parent.width
            height: MAssistant.quickAnswer !== "" ? 22 : 0
            visible: height > 0
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Open in chat"
                color: openArea.containsMouse ? Theme.brighterBlue : Theme.accentSecondary
                font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true }
                MouseArea {
                    id: openArea
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        MAssistant.promoteQuick()
                        Island.open("assistant")
                    }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Copy"
                color: copyArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                font { family: Theme.font; pixelSize: Theme.fontSize - 6 }
                MouseArea {
                    id: copyArea
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Quickshell.clipboardText = MAssistant.quickAnswer
                        MAssistant.toast("info", "Copied")
                    }
                }
            }

            Item { width: Math.max(0, parent.width - 230); height: 1 }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: MAssistant.quickBusy ? "Esc to stop" : "Enter to send"
                color: Theme.textColorDisabled
                font { family: Theme.font; pixelSize: Theme.fontSize - 8 }
            }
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
                if (paths.length > 0)
                    MAssistant.addAttachments(paths.map(p => "file://" + encodeURI(p)), "")
            }
        }
    }
}
