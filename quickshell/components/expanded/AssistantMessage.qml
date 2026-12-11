import QtQuick
import Quickshell
import qs.utils
import qs.modules

// One conversation row: user bubble, Iris/Coda bubble, tool chip or error.
Item {
    id: root

    required property string id
    required property string role
    required property string speaker
    required property string text
    required property string reasoning
    required property string status
    required property string display
    required property string ts
    required property string attachmentsJson
    required property string toolCallsJson
    required property string name
    required property string argsJson
    required property string result
    required property bool voice
    required property bool truncated

    property bool showSpeaker: true

    readonly property bool isUser: role === "user"
    readonly property bool isCoda: speaker === "coda"
    readonly property bool isAgent: role === "tool" && display === "agent"
    readonly property bool isToolChip: role === "tool" && display !== "agent"
    readonly property bool isError: role === "error"
    readonly property bool isAssistant: role === "assistant" || isAgent
    readonly property bool streaming: status === "streaming"
    readonly property bool stopped: status === "stopped"
    readonly property var attachments: {
        try { const v = JSON.parse(attachmentsJson || "[]"); return Array.isArray(v) ? v : [] }
        catch (e) { return [] }
    }
    readonly property var toolCalls: {
        try { const v = JSON.parse(toolCallsJson || "[]"); return Array.isArray(v) ? v : [] }
        catch (e) { return [] }
    }
    readonly property string displayText: text + (streaming && text !== "" ? " ▍" : "")
    readonly property string timeText: ts ? Qt.formatTime(new Date(ts), "hh:mm") : ""
    readonly property real maxBubbleWidth: isUser ? width * 0.82 : width - 42

    width: ListView.view ? ListView.view.width : parent.width
    height: layout.height
    HoverHandler { id: hover }

    function iconForAttachment(a) {
        if (a.kind === "video") return "film"
        if (a.kind === "url") return "link"
        if (a.kind === "folder") return "folder"
        if ((a.mime || "").startsWith("image/")) return "photo"
        if ((a.mime || "").startsWith("audio/") || (a.mime || "").startsWith("video/")) return "film"
        return "text.document"
    }

    function prettyTool(name) {
        const map = {
            run_shell: "Shell Command", find_files: "Find Files", read_file: "Read File",
            list_dir: "List Folder", web_search: "Web Search", fetch_url: "Fetch Page",
            control_light_power: "Light Power", control_light_color: "Light Colour",
            control_light_brightness: "Light Brightness", set_wallpaper: "Set Wallpaper",
            open_path: "Open", merge_pdf: "Merge PDF", compress_video: "Compress Video",
            system_info: "System Info", get_datetime: "Date & Time",
            consult_specialist: "Coda"
        }
        return map[name] || String(name || "Tool").replace(/_/g, " ")
    }

    Column {
        id: layout
        width: parent.width
        spacing: 0

        // ---- assistant / coda --------------------------------------------
        Row {
            id: assistantRow
            width: parent.width
            spacing: 8
            visible: root.isAssistant && !root.isToolChip
            height: visible ? Math.max(26, assistantColumn.height) : 0

            Rectangle {
                width: 26
                height: 26
                radius: 13
                color: root.isCoda ? Qt.alpha(Theme.accent, 0.22) : Qt.alpha(Theme.textColor, 0.10)
                border.width: 1
                border.color: root.isCoda ? Qt.alpha(Theme.accent, 0.6) : Qt.alpha(Theme.textColor, 0.12)

                Text {
                    anchors.centerIn: parent
                    text: root.isCoda ? Icons.get("chevron.left.forwardslash.chevron.right")
                                      : Icons.get("sparkles")
                    color: root.isCoda ? Theme.brighterBlue : Theme.textColor
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 5 }
                }
            }

            Column {
                id: assistantColumn
                width: Math.min(root.maxBubbleWidth, Math.max(80, body.width))
                spacing: 4

                Text {
                    visible: root.showSpeaker || root.isCoda
                    height: visible ? implicitHeight : 0
                    text: root.isCoda ? (MAssistant.specialistName + " · coding specialist")
                                      : MAssistant.generalName
                    color: root.isCoda ? Theme.accentSecondary : Theme.textColorSecondary
                    font { family: Theme.font; pixelSize: Theme.fontSize - 5; bold: true }
                }

                // reasoning
                Column {
                    width: parent.width
                    spacing: 4
                    visible: root.reasoning !== ""
                    height: visible ? implicitHeight : 0

                    Item {
                        width: thinkingRow.implicitWidth
                        height: thinkingRow.implicitHeight

                        Row {
                            id: thinkingRow
                            spacing: 5
                            Text {
                                text: Icons.get("brain.head.profile")
                                color: Theme.textColorDisabled
                                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 5 }
                            }
                            Text {
                                text: "Thinking"
                                color: Theme.textColorDisabled
                                font { family: Theme.font; pixelSize: Theme.fontSize - 5; italic: true }
                            }
                            Text {
                                text: Icons.get(reasonOpen.open ? "chevron.up" : "chevron.down")
                                color: Theme.textColorDisabled
                                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 7 }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: reasonOpen.open = !reasonOpen.open
                        }
                    }

                    Text {
                        visible: reasonOpen.open
                        height: visible ? implicitHeight : 0
                        width: parent.width
                        text: root.reasoning
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        maximumLineCount: 24
                        elide: Text.ElideRight
                        color: Theme.textColorDisabled
                        font { family: Theme.font; pixelSize: Theme.fontSize - 5; italic: true }
                        lineHeight: 1.15
                        lineHeightMode: Text.ProportionalHeight
                    }

                    QtObject { id: reasonOpen; property bool open: false }
                }

                Rectangle {
                    id: body
                    width: Math.min(root.maxBubbleWidth, Math.max(80, inner.implicitWidth + 24))
                    height: inner.height + 16
                    radius: 13
                    color: root.isCoda ? Qt.alpha(Theme.accent, 0.10)
                         : root.isError ? Qt.alpha(Theme.red, 0.13)
                         : Qt.alpha(Theme.textColor, 0.055)
                    border.width: root.isCoda ? 1 : 0
                    border.color: Qt.alpha(Theme.accent, 0.35)

                    Column {
                        id: inner
                        x: 12
                        y: 8
                        width: Math.max(60, Math.min(root.maxBubbleWidth - 24, label.implicitWidth))
                        spacing: 6

                        Text {
                            id: label
                            width: parent.width
                            text: root.displayText
                            textFormat: root.streaming ? Text.PlainText : Text.MarkdownText
                            wrapMode: Text.Wrap
                            color: Theme.textColor
                            font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                            lineHeight: 1.16
                            lineHeightMode: Text.ProportionalHeight
                            onLinkActivated: link => Qt.openUrlExternally(link)
                        }

                        Text {
                            visible: root.streaming && root.text === ""
                            height: visible ? implicitHeight : 0
                            text: root.isCoda ? (MAssistant.specialistName + " is thinking…") : "Thinking…"
                            color: Theme.textColorDisabled
                            font { family: Theme.font; pixelSize: Theme.fontSize - 4; italic: true }
                        }

                        Text {
                            visible: root.truncated
                            height: visible ? implicitHeight : 0
                            text: "Response cut off by the token limit."
                            color: Theme.orange
                            font { family: Theme.font; pixelSize: Theme.fontSize - 6; italic: true }
                        }

                        Flow {
                            width: parent.width
                            spacing: 8
                            visible: root.toolCalls.length > 0
                            height: visible ? implicitHeight : 0
                            Repeater {
                                model: root.toolCalls
                                delegate: Rectangle {
                                    required property var modelData
                                    height: 22
                                    width: toolText.implicitWidth + 22
                                    radius: 7
                                    color: Qt.alpha(Theme.accent, 0.10)
                                    border.width: 1
                                    border.color: Qt.alpha(Theme.accent, 0.25)
                                    Text {
                                        id: toolText
                                        anchors.centerIn: parent
                                        text: root.prettyTool(modelData.function ? modelData.function.name : "")
                                        color: Theme.accentSecondary
                                        font { family: Theme.font; pixelSize: Theme.fontSize - 6 }
                                    }
                                }
                            }
                        }
                    }
                }

                // actions
                Row {
                    spacing: 12
                    height: visible ? 18 : 0
                    visible: hover.hovered || root.streaming

                    Text {
                        text: Icons.get("square.on.square")
                        color: copyArea.containsMouse ? Theme.textColor : Theme.textColorDisabled
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 5 }
                        MouseArea {
                            id: copyArea
                            anchors.fill: parent
                            anchors.margins: -5
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Quickshell.clipboardText = root.text
                                MAssistant.toast("info", "Copied")
                            }
                        }
                    }

                    Text {
                        visible: root.text !== "" && !root.streaming
                        text: Icons.get("speaker.wave.2")
                        color: speakArea.containsMouse ? Theme.textColor : Theme.textColorDisabled
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 5 }
                        MouseArea {
                            id: speakArea
                            anchors.fill: parent
                            anchors.margins: -5
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: MAssistant.say(root.text, root.speaker)
                        }
                    }

                    Text {
                        text: root.timeText + (root.stopped ? " · stopped" : "")
                        color: Theme.textColorDisabled
                        font { family: Theme.font; pixelSize: Theme.fontSize - 7 }
                    }
                }
            }
        }

        // ---- user --------------------------------------------------------
        Item {
            width: parent.width
            visible: root.isUser
            height: visible ? userBubble.height : 0

            Rectangle {
                id: userBubble
                anchors.right: parent.right
                width: Math.min(root.maxBubbleWidth, userInner.implicitWidth + 24)
                height: userInner.height + 16
                radius: 13
                color: Theme.accentBackground
                border.width: 1
                border.color: Qt.alpha(Theme.accent, 0.45)

                Column {
                    id: userInner
                    x: 12
                    y: 8
                    width: Math.min(root.maxBubbleWidth - 24, Math.max(60, userText.implicitWidth))
                    spacing: 6

                    Text {
                        id: userText
                        width: parent.width
                        text: root.text
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                        lineHeight: 1.15
                        lineHeightMode: Text.ProportionalHeight
                    }

                    Flow {
                        width: parent.width
                        spacing: 6
                        visible: root.attachments.length > 0
                        height: visible ? implicitHeight : 0
                        Repeater {
                            model: root.attachments
                            delegate: Rectangle {
                                id: att
                                required property var modelData
                                readonly property string label: modelData.name
                                    || String(modelData.path || modelData.url || "").split("/").pop()
                                height: 24
                                width: Math.min(parent.width, attText.implicitWidth + 34)
                                radius: 7
                                color: Qt.alpha(Theme.textColor, 0.07)
                                border.width: modelData.state === "error" ? 1 : 0
                                border.color: Theme.red

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Icons.get(root.iconForAttachment(att.modelData))
                                    color: Theme.accentSecondary
                                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 5 }
                                }
                                Text {
                                    id: attText
                                    anchors.left: parent.left
                                    anchors.leftMargin: 26
                                    anchors.right: parent.right
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: att.label
                                    elide: Text.ElideMiddle
                                    color: att.modelData.state === "error" ? Theme.red : Theme.textColorSecondary
                                    font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---- tool chip ---------------------------------------------------
        Item {
            width: parent.width
            height: visible ? toolColumn.height : 0
            visible: root.isToolChip

            Column {
                id: toolColumn
                x: 34
                width: parent.width - 34
                spacing: 4

                Rectangle {
                    width: Math.min(parent.width, chipRow.implicitWidth + 20)
                height: 30
                radius: 9
                color: Qt.alpha(Theme.textColor, 0.045)
                border.width: 1
                border.color: Theme.border

                Row {
                    id: chipRow
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7
                    Text {
                        text: Icons.get(root.name === "web_search" || root.name === "fetch_url" ? "globe"
                                      : root.name === "read_file" || root.name === "list_dir" || root.name === "find_files"
                                        ? "folder" : "wrench.and.screwdriver")
                        color: Theme.accentSecondary
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 6 }
                    }
                    Text {
                        text: root.prettyTool(root.name)
                        color: Theme.textColorSecondary
                        font { family: Theme.font; pixelSize: Theme.fontSize - 5; bold: true }
                    }
                    Text {
                        text: root.status === "running" ? "…" : (root.status === "error" ? "failed" : "done")
                        color: root.status === "error" ? Theme.red : Theme.textColorDisabled
                        font { family: Theme.font; pixelSize: Theme.fontSize - 7 }
                    }
                    Text {
                        text: Icons.get(toolOpen.open ? "chevron.up" : "chevron.down")
                        color: Theme.textColorDisabled
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 7 }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: toolOpen.open = !toolOpen.open
                }
            }

            Rectangle {
                visible: toolOpen.open
                width: parent.width
                height: visible ? Math.min(240, detail.implicitHeight + 18) : 0
                radius: 9
                color: Theme.backgroundColor
                border.width: 1
                border.color: Theme.border
                clip: true

                Text {
                    id: detail
                    x: 10
                    y: 8
                    width: parent.width - 20
                    text: {
                        let a = ""
                        try { a = JSON.stringify(JSON.parse(root.argsJson || "{}"), null, 1) }
                        catch (e) { a = root.argsJson }
                        return "$ " + root.prettyTool(root.name) + "\n" + a + "\n\n" + (root.result || "(no output)")
                    }
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 18
                    elide: Text.ElideRight
                    color: Theme.textColorSecondary
                    font { family: Theme.font; pixelSize: Theme.fontSize - 6 }
                }
            }

            QtObject { id: toolOpen; property bool open: false }
            }
        }

        // ---- error -------------------------------------------------------
        Item {
            width: parent.width
            height: visible ? errorBubble.height : 0
            visible: root.isError

            Rectangle {
                id: errorBubble
                x: 34
                width: Math.min(parent.width - 34, errorText.implicitWidth + 24)
                height: errorText.implicitHeight + 16
                radius: 10
                color: Qt.alpha(Theme.red, 0.12)
                border.width: 1
                border.color: Qt.alpha(Theme.red, 0.5)

                Text {
                    id: errorText
                    x: 12
                    y: 8
                    width: Math.min(root.width - 58, implicitWidth)
                    text: root.text
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Theme.red
                    font { family: Theme.font; pixelSize: Theme.fontSize - 3 }
                }
            }
        }
    }
}
