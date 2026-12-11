import QtQuick
import QtQuick.Controls
import qs.utils
import qs.modules

Item {
    id: root

    signal settingsRequested()
    signal collapseRequested()

    readonly property var generalStatus: MAssistant.modelStatus[MAssistant.modelAliases.general] || null
    readonly property var specialistStatus: MAssistant.modelStatus[MAssistant.modelAliases.specialist] || null
    readonly property bool generalLoaded: !!(generalStatus && generalStatus.loaded)
    readonly property bool specialistLoaded: !!(specialistStatus && specialistStatus.loaded)

    function shortModel(name) {
        return String(name || "")
            .replace(/\.gguf$/i, "")
            .replace(/-Q\d.*$/i, "")
    }

    Column {
        anchors.fill: parent
        spacing: 10

        // ---- header ------------------------------------------------------
        Item {
            width: parent.width
            height: 28

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Icons.get("sparkles")
                    color: Theme.brighterBlue
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: MAssistant.generalName
                    color: Theme.textColor
                    font { family: Theme.font; pixelSize: Theme.fontSize; bold: true }
                }
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: Icons.get("sidebar.left")
                color: collapseArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
                MouseArea {
                    id: collapseArea
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.collapseRequested()
                }
            }
        }

        // ---- new chat ----------------------------------------------------
        Rectangle {
            width: parent.width
            height: 34
            radius: 9
            color: newArea.containsMouse ? Qt.lighter(Theme.accentBackground, 1.5) : Theme.accentBackground
            border.width: 1
            border.color: Qt.alpha(Theme.accent, 0.55)

            Row {
                anchors.centerIn: parent
                spacing: 7
                Text {
                    text: Icons.get("plus")
                    color: Theme.brighterBlue
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 5 }
                }
                Text {
                    text: "New chat"
                    color: Theme.textColor
                    font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true }
                }
            }

            MouseArea {
                id: newArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: MAssistant.newSession()
            }
        }

        // ---- search ------------------------------------------------------
        Rectangle {
            width: parent.width
            height: 30
            radius: 8
            color: Theme.backgroundColor
            border.width: search.activeFocus ? 1 : 0
            border.color: Qt.alpha(Theme.accent, 0.5)

            TextField {
                id: search
                anchors.fill: parent
                leftPadding: 28
                rightPadding: 8
                placeholderText: "Search chats"
                placeholderTextColor: Qt.alpha(Theme.textColor, 0.4)
                color: Theme.textColor
                font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                onTextEdited: MAssistant.sessionFilter = text
                background: null
            }
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 9
                anchors.verticalCenter: parent.verticalCenter
                text: Icons.get("magnifyingglass")
                color: Theme.textColorDisabled
                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 6 }
            }
        }

        // ---- session list ------------------------------------------------
        Item {
            width: parent.width
            height: parent.height - y - footer.height - 12

            ListView {
                id: list
                anchors.fill: parent
                clip: true
                spacing: 2
                model: MAssistant.filteredSessions
                boundsBehavior: Flickable.StopAtBounds

                section.property: "group"
                section.delegate: Item {
                    required property string section
                    width: list.width
                    height: 22
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 3
                        text: section.toUpperCase()
                        color: Theme.textColorDisabled
                        font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true; letterSpacing: 0.4 }
                    }
                }

                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool active: modelData.id === MAssistant.activeSessionId
                    property bool editing: false
                    property bool confirming: false
                    width: list.width
                    height: 44
                    HoverHandler { id: rowHover }

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 2
                        anchors.rightMargin: 2
                        radius: 8
                        color: row.active ? Theme.accentBackground
                             : rowHover.hovered ? Qt.alpha(Theme.textColor, 0.05)
                             : "transparent"
                        border.width: row.active ? 1 : 0
                        border.color: Qt.alpha(Theme.accent, 0.35)
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !row.editing && !row.confirming
                        cursorShape: Qt.PointingHandCursor
                        onClicked: MAssistant.openSession(row.modelData.id)
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.right: actionsRow.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        visible: !row.editing && !row.confirming

                        Text {
                            width: parent.width
                            text: row.modelData.title || "New chat"
                            elide: Text.ElideRight
                            color: row.active ? Theme.textColor : Theme.textColorSecondary
                            font { family: Theme.font; pixelSize: Theme.fontSize - 4; bold: row.active }
                        }
                        Text {
                            width: parent.width
                            text: {
                                const p = row.modelData.preview || ""
                                return p !== "" ? p : (row.modelData.message_count > 0 ? "…" : "Empty")
                            }
                            elide: Text.ElideRight
                            color: Theme.textColorDisabled
                            font { family: Theme.font; pixelSize: Theme.fontSize - 7 }
                        }
                    }

                    Text {
                        visible: !row.editing && !row.confirming && !rowHover.hovered
                        anchors.right: parent.right
                        anchors.rightMargin: 9
                        anchors.verticalCenter: parent.verticalCenter
                        text: MAssistant.relativeTime(row.modelData.updated)
                        color: Theme.textColorDisabled
                        font { family: Theme.font; pixelSize: Theme.fontSize - 7 }
                    }

                    Row {
                        id: actionsRow
                        visible: rowHover.hovered && !row.editing && !row.confirming
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Text {
                            text: Icons.get("pencil")
                            color: editArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 7 }
                            MouseArea {
                                id: editArea
                                anchors.fill: parent
                                anchors.margins: -5
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: row.editing = true
                            }
                        }
                        Text {
                            text: Icons.get("trash")
                            color: delArea.containsMouse ? Theme.red : Theme.textColorSecondary
                            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 7 }
                            MouseArea {
                                id: delArea
                                anchors.fill: parent
                                anchors.margins: -5
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: row.confirming = true
                            }
                        }
                    }

                    TextField {
                        visible: row.editing
                        anchors.left: parent.left
                        anchors.leftMargin: 6
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        height: 28
                        text: row.modelData.title || ""
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                        selectByMouse: true
                        onAccepted: {
                            MAssistant.renameSession(row.modelData.id, text)
                            row.editing = false
                        }
                        Keys.onEscapePressed: row.editing = false
                        onVisibleChanged: if (visible) forceActiveFocus()
                    }

                    Row {
                        visible: row.confirming
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5
                        Text {
                            text: "Delete?"
                            color: Theme.red
                            font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true }
                        }
                        Text {
                            text: Icons.get("checkmark")
                            color: confirmArea.containsMouse ? Theme.red : Theme.textColor
                            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 6 }
                            MouseArea {
                                id: confirmArea
                                anchors.fill: parent
                                anchors.margins: -5
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: MAssistant.deleteSession(row.modelData.id)
                            }
                        }
                        Text {
                            text: Icons.get("xmark")
                            color: cancelArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 6 }
                            MouseArea {
                                id: cancelArea
                                anchors.fill: parent
                                anchors.margins: -5
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: row.confirming = false
                            }
                        }
                    }
                }
            }

            Column {
                anchors.centerIn: parent
                spacing: 6
                visible: MAssistant.filteredSessions.length === 0
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Icons.get("bubble.left.and.bubble.right")
                    color: Theme.textColorDisabled
                    font { family: Theme.iconFont; pixelSize: Theme.fontSizeBig }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: MAssistant.sessions.length === 0 ? "No chats yet" : "No matches"
                    color: Theme.textColorDisabled
                    font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                }
            }
        }

        // ---- footer ------------------------------------------------------
        Column {
            id: footer
            width: parent.width
            spacing: 6

            Rectangle { width: parent.width; height: 1; color: Theme.border }

            Item {
                width: parent.width
                height: 20
                Rectangle {
                    id: gDot
                    anchors.left: parent.left
                    anchors.leftMargin: 7
                    anchors.verticalCenter: parent.verticalCenter
                    width: 6
                    height: 6
                    radius: 3
                    color: root.generalLoaded ? Theme.green : Theme.textColorDisabled
                }
                Text {
                    anchors.left: gDot.right
                    anchors.leftMargin: 7
                    anchors.verticalCenter: parent.verticalCenter
                    text: MAssistant.generalName + " · " + root.shortModel(MAssistant.config?.general?.model)
                    color: Theme.textColorSecondary
                    elide: Text.ElideRight
                    width: parent.width - 90
                    font { family: Theme.font; pixelSize: Theme.fontSize - 7 }
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.generalStatus ? (root.generalLoaded
                        ? ((MAssistant.config?.general?.ngl ?? 99) > 0 ? "GPU" : "CPU")
                        : "idle") : ""
                    color: Theme.textColorDisabled
                    font { family: Theme.font; pixelSize: Theme.fontSize - 8 }
                }
            }

            Item {
                width: parent.width
                height: MAssistant.specialistEnabled ? 20 : 0
                visible: MAssistant.specialistEnabled
                Rectangle {
                    id: cDot
                    anchors.left: parent.left
                    anchors.leftMargin: 7
                    anchors.verticalCenter: parent.verticalCenter
                    width: 6
                    height: 6
                    radius: 3
                    color: root.specialistLoaded ? Theme.accentSecondary : Theme.textColorDisabled
                }
                Text {
                    anchors.left: cDot.right
                    anchors.leftMargin: 7
                    anchors.verticalCenter: parent.verticalCenter
                    text: MAssistant.specialistName + " · " + root.shortModel(MAssistant.config?.specialist?.model)
                    color: Theme.textColorSecondary
                    elide: Text.ElideRight
                    width: parent.width - 90
                    font { family: Theme.font; pixelSize: Theme.fontSize - 7 }
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: MAssistant.config?.specialist?.ngl > 0 ? "GPU" : "CPU"
                    color: Theme.textColorDisabled
                    font { family: Theme.font; pixelSize: Theme.fontSize - 8 }
                }
            }

            Item {
                width: parent.width
                height: 24
                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Settings"
                    color: gearArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                    font { family: Theme.font; pixelSize: Theme.fontSize - 6 }
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: Icons.get("gearshape")
                    color: gearArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 5 }
                }
                MouseArea {
                    id: gearArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.settingsRequested()
                }
            }

            Item {
                width: parent.width
                height: MAssistant.contextMax > 0 ? 14 : 0
                visible: MAssistant.contextMax > 0
                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Context " + Math.round(MAssistant.contextUsed / 100) / 10 + "k / " + Math.round(MAssistant.contextMax / 1000) + "k"
                    color: Theme.textColorDisabled
                    font { family: Theme.font; pixelSize: Theme.fontSize - 8 }
                }
                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 54
                    height: 3
                    radius: 1.5
                    color: Theme.border
                    Rectangle {
                        width: parent.width * Math.min(1, MAssistant.contextUsed / Math.max(1, MAssistant.contextMax))
                        height: parent.height
                        radius: 1.5
                        color: width > parent.width * 0.85 ? Theme.orange : Theme.accent
                    }
                }
            }
        }
    }
}
