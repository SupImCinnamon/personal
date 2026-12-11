import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import qs.utils
import qs.modules

// Screen share picker: a whole screen (live preview) or a single window.
// State lives in MScreencast so both islands show the same thing.
FocusScope {
    id: picker
    signal accepted(var uris)   // unused, kept for PortalExpanded's interface
    signal cancelled()

    readonly property bool both: MScreencast.allowScreens && MScreencast.allowWindows

    // The windows list uses the full body height; the screen previews need less.
    // PortalExpanded shrinks the island by this much, so switching tabs morphs it.
    readonly property real fullBodyHeight: 300
    readonly property real shrink: MScreencast.tab === "screens"
        ? Math.max(0, fullBodyHeight - screenRow.implicitHeight - 8) : 0

    Keys.onReturnPressed: MScreencast.share()
    Keys.onEnterPressed: MScreencast.share()
    Keys.onEscapePressed: cancelled()
    Keys.onTabPressed: MScreencast.setTab(MScreencast.tab === "screens" ? "windows" : "screens")
    Keys.onLeftPressed: if (MScreencast.tab === "screens") MScreencast.step(-1)
    Keys.onRightPressed: if (MScreencast.tab === "screens") MScreencast.step(1)
    Keys.onUpPressed: if (MScreencast.tab === "windows") MScreencast.step(-1)
    Keys.onDownPressed: if (MScreencast.tab === "windows") MScreencast.step(1)

    Component.onCompleted: focusTab()
    Connections {
        target: MScreencast
        function onTabChanged() { picker.focusTab() }
    }
    function focusTab() {
        if (MScreencast.tab === "windows") filter.forceActiveFocus()
        else picker.forceActiveFocus()
    }

    // Swallow clicks on empty space; otherwise they reach the island and collapse it.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    }

    Column {
        anchors.fill: parent
        spacing: 16

        // ---- header: who's asking + Screens / Windows ---------------------------
        Item {
            width: parent.width
            height: 44

            Image {
                id: appIcon
                width: 40
                height: 40
                anchors.verticalCenter: parent.verticalCenter
                source: MScreencast.app.icon
                sourceSize: Qt.size(80, 80)
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
            }

            Column {
                anchors.left: appIcon.right
                anchors.leftMargin: 12
                anchors.right: tabs.left
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                Text {
                    width: parent.width
                    text: MScreencast.app.name
                    elide: Text.ElideRight
                    color: Theme.textColor
                    font { family: Theme.font; pixelSize: Theme.fontSize; bold: true }
                }
                Text {
                    width: parent.width
                    text: "wants to share your screen"
                    elide: Text.ElideRight
                    color: Qt.lighter(Theme.backgroundColor, 4)
                    font { family: Theme.font; pixelSize: Theme.fontSize - 4; bold: true }
                }
            }

            // Segmented control with a sliding highlight.
            Rectangle {
                id: tabs
                visible: picker.both
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 280
                height: 36
                radius: 12
                color: Theme.backgroundColor

                Rectangle {
                    x: 3 + (MScreencast.tab === "screens" ? 0 : (tabs.width - 6) / 2)
                    y: 3
                    width: (tabs.width - 6) / 2
                    height: tabs.height - 6
                    radius: 9
                    color: Theme.backgroundColorTertiary
                    border.color: Qt.alpha(Theme.textColor, 0.08)
                    Behavior on x { SpringAnimation { spring: 5; damping: 0.4; epsilon: 0.3 } }
                }

                Row {
                    anchors.fill: parent
                    anchors.margins: 3
                    Repeater {
                        model: [
                            { key: "screens", label: "Screens", icon: "display" },
                            { key: "windows", label: "Windows", icon: "macwindow" }
                        ]
                        delegate: Item {
                            id: seg
                            required property var modelData
                            readonly property bool on: MScreencast.tab === modelData.key
                            width: (tabs.width - 6) / 2
                            height: tabs.height - 6

                            Row {
                                anchors.centerIn: parent
                                spacing: 8
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Icons.get(seg.modelData.icon)
                                    color: seg.on ? Theme.textColor : Theme.textColorSecondary
                                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 3 }
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: seg.modelData.label
                                    color: seg.on || segArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                                    font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: seg.on }
                                }
                            }
                            MouseArea {
                                id: segArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: MScreencast.setTab(seg.modelData.key)
                            }
                        }
                    }
                }
            }
        }

        // ---- body -----------------------------------------------------------------
        Item {
            width: parent.width
            height: picker.fullBodyHeight - picker.shrink

            // -- screens: live previews laid out like the real monitors --
            Row {
                id: screenRow
                visible: MScreencast.tab === "screens"
                anchors.centerIn: parent
                spacing: 24

                readonly property int count: Math.max(1, MScreencast.screens.length)
                readonly property real cardWidth: Math.min(
                    (parent.width - spacing * (count - 1)) / count,
                    (picker.fullBodyHeight - 34) * 16 / 9)

                Repeater {
                    model: MScreencast.screens

                    delegate: Column {
                        id: card
                        required property var modelData
                        readonly property bool selected: MScreencast.isSelected("monitor", modelData.name)
                        spacing: 10
                        scale: cardArea.containsMouse && !selected ? 1.015 : 1
                        Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

                        Item {
                            width: screenRow.cardWidth
                            height: width * card.modelData.height / card.modelData.width

                            ClippingRectangle {
                                anchors.fill: parent
                                anchors.margins: 4
                                radius: 12
                                color: Theme.backgroundColor

                                ScreencopyView {
                                    anchors.fill: parent
                                    captureSource: card.modelData
                                    live: true
                                }
                            }

                            // selection ring, sits just outside the preview
                            Rectangle {
                                anchors.fill: parent
                                radius: 16
                                color: "transparent"
                                border.width: card.selected ? 3 : 1
                                border.color: card.selected ? Theme.accent
                                    : cardArea.containsMouse ? Qt.alpha(Theme.textColor, 0.3)
                                    : Qt.alpha(Theme.textColor, 0.1)
                                Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
                            }

                            MouseArea {
                                id: cardArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: MScreencast.select("monitor", card.modelData.name)
                                onDoubleClicked: {
                                    MScreencast.select("monitor", card.modelData.name)
                                    MScreencast.share()
                                }
                            }
                        }

                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 8
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Icons.get(card.selected ? "checkmark.circle.fill" : "display")
                                color: card.selected ? Theme.accent : Theme.textColorSecondary
                                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 3 }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: card.modelData.name
                                color: card.selected ? Theme.textColor : Qt.lighter(Theme.textColorSecondary, 1.2)
                                font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: card.selected }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: card.modelData.width + " × " + card.modelData.height
                                color: Qt.lighter(Theme.backgroundColor, 4)
                                font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                            }
                        }
                    }
                }
            }

            // -- windows: filter + list --
            Column {
                visible: MScreencast.tab === "windows"
                anchors.fill: parent
                spacing: 10

                TextField {
                    id: filter
                    width: parent.width
                    height: 38
                    leftPadding: 40
                    text: MScreencast.query
                    placeholderText: "Filter windows by app or title"
                    color: Theme.textColor
                    placeholderTextColor: Qt.alpha(Theme.textColor, 0.5)
                    font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                    onTextEdited: MScreencast.query = text
                    onAccepted: MScreencast.share()
                    Keys.onEscapePressed: {
                        if (MScreencast.query !== "") MScreencast.query = ""
                        else picker.cancelled()
                    }
                    Keys.onUpPressed: MScreencast.step(-1)
                    Keys.onDownPressed: MScreencast.step(1)
                    Keys.onTabPressed: MScreencast.setTab("screens")

                    background: Rectangle {
                        radius: 12
                        color: filter.activeFocus ? Theme.accentBackgroundDark : Theme.backgroundColor
                        border.color: filter.activeFocus ? Qt.lighter(Theme.accentBackground, 3) : Theme.backgroundColor
                        border.width: filter.activeFocus ? 1 : 0
                    }
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 13
                        anchors.verticalCenter: parent.verticalCenter
                        text: Icons.get("magnifyingglass")
                        color: Qt.lighter(Theme.backgroundColor, 4)
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 1 }
                    }
                }

                Item {
                    width: parent.width
                    height: parent.height - filter.height - parent.spacing

                    Text {
                        anchors.centerIn: parent
                        visible: MScreencast.filteredWindows.length === 0
                        text: MScreencast.windows.length === 0 ? "No windows to share"
                            : "No windows match “" + MScreencast.query.trim() + "”"
                        color: Qt.lighter(Theme.backgroundColor, 4)
                        font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }
                    }

                    ListView {
                        id: windowList
                        anchors.fill: parent
                        clip: true
                        spacing: 2
                        boundsBehavior: Flickable.StopAtBounds
                        model: MScreencast.filteredWindows
                        currentIndex: MScreencast.filteredWindows.findIndex(w => MScreencast.isSelected("window", w.id))
                        highlightFollowsCurrentItem: false
                        onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            readonly property bool selected: MScreencast.isSelected("window", modelData.id)
                            readonly property var info: Util.appInfo(modelData.app_id)
                            width: ListView.view.width
                            height: 52
                            radius: 12
                            color: selected ? Theme.accentBackground : rowArea.containsMouse ? Theme.backgroundColor : "transparent"
                            border.width: selected ? 1 : 0
                            border.color: Theme.blue
                            Behavior on color { ColorAnimation { duration: 100 } }

                            Image {
                                id: rowIcon
                                anchors.left: parent.left
                                anchors.leftMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                width: 32
                                height: 32
                                source: row.info.icon
                                sourceSize: Qt.size(64, 64)
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                mipmap: true
                            }

                            Column {
                                anchors.left: rowIcon.right
                                anchors.leftMargin: 12
                                anchors.right: badge.left
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1
                                Text {
                                    width: parent.width
                                    text: row.modelData.title || row.info.name
                                    elide: Text.ElideRight
                                    color: Theme.textColor
                                    font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                                }
                                Text {
                                    width: parent.width
                                    text: row.info.name
                                    elide: Text.ElideRight
                                    color: Qt.lighter(Theme.backgroundColor, 4)
                                    font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                                }
                            }

                            // where the window lives: "DP-3 · 2"
                            Rectangle {
                                id: badge
                                anchors.right: check.left
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                width: badgeText.implicitWidth + 16
                                height: 22
                                radius: 7
                                color: Qt.alpha(Theme.textColor, 0.06)
                                Text {
                                    id: badgeText
                                    anchors.centerIn: parent
                                    text: (row.modelData.output ?? "?") + " · " + (row.modelData.workspace ?? "?")
                                    color: Theme.textColorSecondary
                                    font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                                }
                            }

                            Text {
                                id: check
                                anchors.right: parent.right
                                anchors.rightMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                text: Icons.get(row.selected ? "checkmark.circle.fill" : "circle")
                                color: row.selected ? Theme.accent : Qt.alpha(Theme.textColor, 0.25)
                                font { family: Theme.iconFont; pixelSize: Theme.fontSize }
                            }

                            MouseArea {
                                id: rowArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: MScreencast.select("window", row.modelData.id)
                                onDoubleClicked: {
                                    MScreencast.select("window", row.modelData.id)
                                    MScreencast.share()
                                }
                            }
                        }
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.backgroundColor }

        // ---- footer: what will be shared + buttons ---------------------------------
        Item {
            width: parent.width
            height: 40

            Row {
                anchors.left: parent.left
                anchors.right: buttons.left
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                visible: MScreencast.selected !== null

                Rectangle {
                    width: 28
                    height: 28
                    radius: 8
                    color: Theme.accentBackground
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        anchors.centerIn: parent
                        text: Icons.get(MScreencast.selected?.kind === "window" ? "macwindow" : "display")
                        color: Theme.brighterBlue
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 38
                    elide: Text.ElideRight
                    textFormat: Text.StyledText
                    text: "<font color='" + Theme.textColorSecondary + "'>"
                        + (MScreencast.selected?.kind === "window" ? "Window" : "Screen") + "</font>&nbsp;&nbsp;"
                        + MScreencast.summary.replace(/&/g, "&amp;").replace(/</g, "&lt;")
                    color: Theme.textColor
                    font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                }
            }

            Row {
                id: buttons
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                PillButton {
                    label: "Cancel"
                    onClicked: picker.cancelled()
                }
                PillButton {
                    primary: true
                    icon: "dot.radiowaves.left.and.right"
                    label: "Share"
                    active: MScreencast.selected !== null
                    onClicked: MScreencast.share()
                }
            }
        }
    }
}
