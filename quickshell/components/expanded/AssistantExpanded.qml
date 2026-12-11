import QtQuick
import QtQuick.Controls
import qs.utils
import qs.modules
import qs.bar

// Full conversation view and the compact quick-command bar.
FocusScope {
    id: root

    anchors.fill: parent
    anchors.margins: 16

    property bool isDroppingFiles: false
    property bool editingTitle: false

    readonly property bool quickMode: MAssistant.mode === "quick"
    readonly property real fullWidth: 965
    readonly property real fullHeight: 760
    readonly property real quickWidth: Number(MAssistant.config?.ui?.quick_width ?? 620)
    readonly property real quickAttach: MAssistant.pendingAttachments.length > 0 ? 30 : 0
    readonly property real quickHeight: Math.min(470, 96 + quickAttach
        + (MAssistant.pendingConfirm !== null ? 50 : 0)
        + Math.min(quickView.resultsHeight, 220)
        + (MAssistant.quickAnswer !== "" ? 22 : 0))

    // Read by DynamicIsland: the pill's expanded size starts at the full chat
    // size and the quick view shrinks it with negative extras.
    readonly property real extraWidth: quickMode ? quickWidth - fullWidth : 0
    readonly property real extraHeight: quickMode ? quickHeight - fullHeight : 0

    // ---- drag hooks called by the island's DropArea ----------------------
    function dragMoved(src, x, y) {
        isDroppingFiles = true
    }

    function dragLeft() {
        isDroppingFiles = false
    }

    function dropped(src, x, y, urls, text) {
        isDroppingFiles = false
        MAssistant.addAttachments(urls, text)
    }

    Component.onCompleted: {
        MAssistant.start()
        if (!quickMode) MAssistant.ensureChat()
        MAssistant.loadModels()
        Qt.callLater(quickMode ? quickView.forceFocus : composer.forceFocus)
    }

    Component.onDestruction: {
        MAssistant.settingsOpen = false
        if (MAssistant.voiceActive) MAssistant.setVoice(false)
    }

    onQuickModeChanged: Qt.callLater(quickMode ? quickView.forceFocus : composer.forceFocus)

    // ======================================================================
    // quick bar
    // ======================================================================
    AssistantQuickView {
        id: quickView
        anchors.fill: parent
        visible: root.quickMode
    }

    // ======================================================================
    // full chat
    // ======================================================================
    Row {
        anchors.fill: parent
        visible: !root.quickMode
        spacing: 0

        // ---- sidebar -----------------------------------------------------
        Item {
            id: sidebarWrap
            width: MAssistant.sidebarOpen ? 230 : 0
            height: parent.height
            clip: true
            visible: width > 0

            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

            AssistantSidebar {
                width: 230
                height: parent.height
                anchors.right: parent.right
                onSettingsRequested: MAssistant.settingsOpen = true
                onCollapseRequested: MAssistant.sidebarOpen = false
            }
        }

        Rectangle {
            width: MAssistant.sidebarOpen ? 1 : 0
            height: parent.height
            color: Theme.border
            visible: MAssistant.sidebarOpen
        }

        // ---- main --------------------------------------------------------
        Item {
            id: main
            width: parent.width - sidebarWrap.width - (MAssistant.sidebarOpen ? 1 : 0)
            height: parent.height

            // header
            Item {
                id: header
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 40

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Text {
                        visible: !MAssistant.sidebarOpen
                        anchors.verticalCenter: parent.verticalCenter
                        text: Icons.get("sidebar.left")
                        color: openSideArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
                        MouseArea {
                            id: openSideArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: MAssistant.sidebarOpen = true
                        }
                    }

                    Text {
                        visible: !MAssistant.sidebarOpen
                        anchors.verticalCenter: parent.verticalCenter
                        text: Icons.get("plus")
                        color: newArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
                        MouseArea {
                            id: newArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: MAssistant.newSession()
                        }
                    }

                    Item {
                        width: Math.min(360, main.width * 0.46)
                        height: 30

                        Text {
                            visible: !root.editingTitle
                            width: parent.width
                            anchors.verticalCenter: parent.verticalCenter
                            text: MAssistant.activeTitle || "New chat"
                            elide: Text.ElideRight
                            color: Theme.textColor
                            font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.IBeamCursor
                                onDoubleClicked: root.editingTitle = true
                            }
                        }

                        TextField {
                            visible: root.editingTitle
                            anchors.fill: parent
                            text: MAssistant.activeTitle
                            color: Theme.textColor
                            font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }
                            selectByMouse: true
                            background: Rectangle {
                                radius: 7
                                color: Theme.backgroundColor
                                border.width: 1
                                border.color: Qt.alpha(Theme.accent, 0.5)
                            }
                            onAccepted: {
                                MAssistant.renameSession(MAssistant.activeSessionId, text)
                                root.editingTitle = false
                            }
                            Keys.onEscapePressed: root.editingTitle = false
                            onVisibleChanged: if (visible) forceActiveFocus()
                        }
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Text {
                        visible: MAssistant.phase === "error" || MAssistant.phase === "stopped"
                              || MAssistant.serverError !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: MAssistant.phase === "stopped" ? "Start" : "Retry"
                        color: retryArea.containsMouse ? Theme.orange : Theme.textColorSecondary
                        font { family: Theme.font; pixelSize: Theme.fontSize - 5; bold: true }
                        MouseArea {
                            id: retryArea
                            anchors.fill: parent
                            anchors.margins: -5
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: MAssistant.phase === "stopped"
                                ? MAssistant.start()
                                : MAssistant.retry()
                        }
                    }

                    // participant chips
                    Rectangle {
                        height: 22
                        width: irisChip.implicitWidth + 18
                        radius: 11
                        color: Theme.accentBackground
                        border.width: 1
                        border.color: Qt.alpha(Theme.accent, 0.35)
                        Row {
                            id: irisChip
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Icons.get("sparkles")
                                color: Theme.brighterBlue
                                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 7 }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: MAssistant.generalName
                                color: Theme.textColor
                                font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true }
                            }
                        }
                    }

                    Rectangle {
                        visible: MAssistant.specialistEnabled
                        height: 22
                        width: visible ? codaChip.implicitWidth + 18 : 0
                        radius: 11
                        color: MAssistant.participants.includes("coda")
                            ? Qt.alpha(Theme.accent, 0.20) : Theme.backgroundColor
                        border.width: 1
                        border.color: MAssistant.participants.includes("coda")
                            ? Qt.alpha(Theme.accent, 0.55) : Theme.border
                        Row {
                            id: codaChip
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Icons.get("chevron.left.forwardslash.chevron.right")
                                color: MAssistant.participants.includes("coda") ? Theme.accentSecondary : Theme.textColorDisabled
                                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 7 }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: MAssistant.specialistName
                                color: MAssistant.participants.includes("coda") ? Theme.textColor : Theme.textColorDisabled
                                font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!MAssistant.specialistEnabled) {
                                    MAssistant.toast("info", "Enable " + MAssistant.specialistName + " in settings first.")
                                    return
                                }
                                const p = MAssistant.participants.slice()
                                const i = p.indexOf("coda")
                                if (i >= 0) p.splice(i, 1)
                                else p.push("coda")
                                MAssistant.setParticipants(p)
                            }
                        }
                    }

                    // voice
                    Rectangle {
                        width: 30
                        height: 30
                        radius: 15
                        color: MAssistant.voiceActive ? Qt.alpha(Theme.green, 0.18)
                             : voiceArea.containsMouse ? Theme.backgroundColorSecondary : "transparent"
                        border.width: MAssistant.voiceActive ? 1 : 0
                        border.color: Qt.alpha(Theme.green, 0.55)

                        Text {
                            anchors.centerIn: parent
                            text: MAssistant.voiceActive ? Icons.get("phone.down.fill") : Icons.get("waveform")
                            color: MAssistant.voiceActive ? Theme.green : Theme.textColorSecondary
                            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 5 }
                        }
                        MouseArea {
                            id: voiceArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!(MAssistant.config?.voice?.enabled ?? true)) {
                                    MAssistant.toast("info", "Voice mode is disabled in settings.")
                                    return
                                }
                                MAssistant.toggleVoice()
                            }
                        }
                    }

                    // settings
                    Rectangle {
                        width: 30
                        height: 30
                        radius: 15
                        color: settingsArea.containsMouse ? Theme.backgroundColorSecondary : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: Icons.get("gearshape")
                            color: settingsArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 5 }
                        }
                        MouseArea {
                            id: settingsArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: MAssistant.settingsOpen = !MAssistant.settingsOpen
                        }
                    }
                }
            }

            // conversation
            Item {
                id: listArea
                anchors.top: header.bottom
                anchors.topMargin: 10
                anchors.bottom: composer.top
                anchors.bottomMargin: 8
                anchors.left: parent.left
                anchors.right: parent.right

                ListView {
                    id: list
                    anchors.fill: parent
                    clip: true
                    spacing: 12
                    model: MAssistant.messages
                    boundsBehavior: Flickable.StopAtBounds
                    property bool stick: true

                    delegate: AssistantMessage {
                        showSpeaker: MAssistant.participants.includes("coda")
                    }

                    onMovementEnded: stick = (contentY + height >= contentHeight - 40)
                    onContentHeightChanged: if (stick) Qt.callLater(positionViewAtEnd)
                    onCountChanged: Qt.callLater(positionViewAtEnd)
                }

                // empty state
                Column {
                    anchors.centerIn: parent
                    spacing: 10
                    visible: MAssistant.messages.count === 0
                    width: Math.min(parent.width, 460)

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Icons.get("sparkles")
                        color: Qt.alpha(Theme.brighterBlue, 0.9)
                        font { family: Theme.iconFont; pixelSize: Theme.fontSizeBig }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "How can I help?"
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize + 4; bold: true }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: "I can read files, search the web, run commands and work with "
                              + MAssistant.specialistName + " on code."
                        color: Theme.textColorSecondary
                        font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 8
                        Repeater {
                            model: ["What's on my Desktop?", "Summarize a link", "Help me code…"]
                            delegate: Rectangle {
                                required property string modelData
                                height: 28
                                width: suggestion.implicitWidth + 22
                                radius: 14
                                color: sugArea.containsMouse ? Theme.accentBackground : Theme.backgroundColorSecondary
                                border.width: 1
                                border.color: sugArea.containsMouse ? Qt.alpha(Theme.accent, 0.5) : Theme.border
                                Text {
                                    id: suggestion
                                    anchors.centerIn: parent
                                    text: modelData
                                    color: Theme.textColorSecondary
                                    font { family: Theme.font; pixelSize: Theme.fontSize - 6 }
                                }
                                MouseArea {
                                    id: sugArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: composer.setText(modelData)
                                }
                            }
                        }
                    }
                }

                // jump to latest
                Rectangle {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 8
                    visible: !list.stick && list.contentHeight > list.height
                    height: 26
                    width: latest.implicitWidth + 20
                    radius: 13
                    color: Theme.backgroundColorSecondary
                    border.width: 1
                    border.color: Theme.border
                    z: 5
                    Text {
                        id: latest
                        anchors.centerIn: parent
                        text: Icons.get("arrow.down") + "  Latest"
                        color: Theme.textColorSecondary
                        font { family: Theme.font; pixelSize: Theme.fontSize - 6 }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            list.positionViewAtEnd()
                            list.stick = true
                        }
                    }
                }
            }

            // composer
            AssistantComposer {
                id: composer
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
            }

            // voice overlay
            AssistantVoiceView {
                anchors.fill: parent
                visible: MAssistant.voiceActive
                z: 10
            }

            // settings overlay
            AssistantSettings {
                anchors.fill: parent
                visible: MAssistant.settingsOpen
                z: 11
                onClosed: MAssistant.settingsOpen = false
            }

            // drop overlay
            Rectangle {
                anchors.fill: parent
                visible: root.isDroppingFiles
                color: Qt.alpha(Theme.pillColor, 0.82)
                radius: 16
                border.width: 2
                border.color: Qt.alpha(Theme.accent, 0.7)
                z: 12

                Column {
                    anchors.centerIn: parent
                    spacing: 8
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Icons.get("rectangle.and.paperclip")
                        color: Theme.brighterBlue
                        font { family: Theme.iconFont; pixelSize: Theme.fontSizeBig }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Drop files or links to attach"
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }
                    }
                }
            }
        }
    }

    // ---- toast -----------------------------------------------------------
    Rectangle {
        id: toast
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.quickMode ? 8 : 64
        visible: MAssistant.toastText !== ""
        width: Math.min(parent.width - 24, toastText.implicitWidth + 26)
        height: 28
        radius: 14
        color: MAssistant.toastKind === "error" ? Qt.alpha(Theme.red, 0.92)
             : Theme.backgroundColorSecondary
        border.width: 1
        border.color: MAssistant.toastKind === "error" ? Theme.red : Theme.border
        z: 20

        Text {
            id: toastText
            anchors.centerIn: parent
            text: MAssistant.toastText
            color: Theme.textColor
            elide: Text.ElideRight
            width: parent.width - 20
            horizontalAlignment: Text.AlignHCenter
            font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true }
        }
    }
}
