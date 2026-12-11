import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import qs.utils
import qs.modules
import qs.bar

// Unified launcher: apps, open windows, calculator and a web fallback.
// State lives in MAppLauncher; this only renders and handles input.
FocusScope {
    id: view

    readonly property var results: MAppLauncher.results
    readonly property var current: results[MAppLauncher.selected] ?? null
    readonly property bool calcMode: results.some(r => r.kind === "calc")
    readonly property string modeLabel: calcMode ? "Calc"
        : (results.length > 0 && results.every(r => r.kind === "web") ? "Web" : "Apps")

    // ---- dynamic height ---------------------------------------------------
    // The island is sized from these; extraHeight is negative so it can shrink
    // below the registry's expanded size when there are fewer results.
    readonly property int rowHeight: 40
    readonly property int sectionHeight: 24
    readonly property int maxListHeight: 276

    readonly property int sectionCount: {
        let n = 0
        let last = ""
        for (const r of results) {
            if (r.section !== last) { n++; last = r.section }
        }
        return n
    }

    readonly property int listHeight: {
        if (results.length === 0) return 80
        const items = sectionCount + results.length
        const full = sectionCount * sectionHeight + results.length * rowHeight
                   + Math.max(0, items - 1) * 2
        return Math.min(full, maxListHeight)
    }

    // Chrome: 14px margins, 40px header, two 1px dividers, 40px footer, 4×8px gaps.
    readonly property real extraHeight: (142 + listHeight) - 418

    // The chip must stay the same width for every mode, or the search field
    // shuffles sideways as you type. "Calc" is the widest label.
    TextMetrics {
        id: modeMetrics
        text: "Calc"
        font { family: Theme.font; pixelSize: Theme.fontSize - 4; bold: true }
    }

    readonly property string actionText: {
        const c = current
        if (!c) return "No results"
        if (c.kind === "app") return "Open " + c.app.name
        if (c.kind === "window") return "Jump to " + c.window.title
        if (c.kind === "calc") return "Copy result " + MAppLauncher.formatNumber(c.value)
        return "Search the web"
    }

    anchors.fill: parent

    function activate(index) {
        if (!results[index]) return
        MAppLauncher.choose(index)
        Island.close("appLauncher")
    }

    Component.onCompleted: {
        MAppLauncher.open = true
        field.forceActiveFocus()
    }
    Component.onDestruction: MAppLauncher.open = false

    // Swallow clicks on empty space; otherwise they reach the island and close it.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    }

    Column {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 8

        // ---- header: mode chip + search ----------------------------------
        Row {
            width: parent.width
            height: 40
            spacing: 10

            // Matches the file chooser's lens pill. The width is fixed to the
            // widest mode label; the actual dot + label are centred inside it.
            Rectangle {
                id: chip
                width: chipDot.implicitWidth + chipContent.spacing + modeMetrics.advanceWidth + 24
                height: 30
                radius: 15
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.darkBlue
                border.color: Theme.blue
                border.width: 1

                Row {
                    id: chipContent
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7
                    Text {
                        id: chipDot
                        anchors.verticalCenter: parent.verticalCenter
                        text: Icons.get("circle.fill")
                        color: Theme.brighterBlue
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 6 }
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: Theme.brighterBlue
                            shadowBlur: 1.0
                            shadowHorizontalOffset: 0
                            shadowVerticalOffset: 0
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: modeMetrics.advanceWidth
                        horizontalAlignment: Text.AlignHCenter
                        text: view.modeLabel
                        color: Theme.brighterBlue
                        font { family: Theme.font; pixelSize: Theme.fontSize - 4; bold: true }
                    }
                }
            }

            TextField {
                id: field
                width: parent.width - chip.width - parent.spacing
                height: 40
                anchors.verticalCenter: parent.verticalCenter
                text: MAppLauncher.query
                placeholderText: "Search apps and windows…"
                color: Theme.textColor
                placeholderTextColor: Qt.alpha(Theme.textColor, 0.5)
                font { family: Theme.font; pixelSize: Theme.fontSize - 1 }
                leftPadding: 40
                rightPadding: 16
                selectByMouse: true

                onTextEdited: MAppLauncher.query = text
                onAccepted: view.activate(MAppLauncher.selected)
                Keys.onDownPressed: event => { MAppLauncher.move(1); event.accepted = true }
                Keys.onUpPressed: event => { MAppLauncher.move(-1); event.accepted = true }
                Keys.onEscapePressed: event => {
                    // Like the file chooser: clear the search first, close second.
                    if (MAppLauncher.query !== "") MAppLauncher.query = ""
                    else Island.close("appLauncher")
                    event.accepted = true
                }

                background: Rectangle {
                    radius: 12
                    color: field.activeFocus ? Theme.accentBackgroundDark : Theme.backgroundColor
                    border.color: field.activeFocus ? Qt.lighter(Theme.accentBackground, 3) : Theme.backgroundColor
                    border.width: field.activeFocus ? 1 : 0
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
        }

        Rectangle { width: parent.width; height: 1; color: Theme.backgroundColor }

        // ---- results ------------------------------------------------------
        Item {
            width: parent.width
            height: view.listHeight

            ListView {
                id: list
                anchors.fill: parent
                visible: view.results.length > 0
                clip: true
                spacing: 2
                model: view.results
                currentIndex: MAppLauncher.selected
                boundsBehavior: Flickable.StopAtBounds

                onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

                section.property: "section"
                section.delegate: Item {
                    required property string section
                    width: ListView.view.width
                    height: view.sectionHeight
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 5
                        text: section
                        color: Qt.lighter(Theme.backgroundColor, 4)
                        font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true }
                    }
                }

                delegate: Item {
                    id: row
                    required property int index
                    required property var modelData
                    readonly property bool active: MAppLauncher.selected === index

                    width: list.width
                    height: view.rowHeight

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 4
                        anchors.rightMargin: 4
                        radius: 10
                        color: row.active ? Theme.accentBackground
                             : rowArea.containsMouse ? "#14ffffff" : "transparent"
                        border.width: row.active ? 1 : 0
                        border.color: Theme.blue
                        Behavior on color { ColorAnimation { duration: 100 } }
                    }

                    Item {
                        id: iconBox
                        width: 32
                        height: 32
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            anchors.fill: parent
                            radius: 8
                            color: Qt.alpha(Theme.textColor, 0.06)
                            visible: row.modelData.kind === "calc" || row.modelData.kind === "web"
                            Text {
                                anchors.centerIn: parent
                                text: row.modelData.kind === "calc"
                                    ? Icons.get("plus.forwardslash.minus") : Icons.get("globe")
                                color: row.modelData.kind === "calc" ? Theme.orange : Theme.brighterBlue
                                font { family: Theme.iconFont; pixelSize: Theme.fontSize + 2 }
                            }
                        }

                        Image {
                            anchors.fill: parent
                            visible: row.modelData.kind === "app" || row.modelData.kind === "window"
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                            sourceSize: Qt.size(64, 64)
                            source: {
                                const m = row.modelData
                                if (m.kind === "app")
                                    return m.app.icon ? Quickshell.iconPath(m.app.icon, "application-x-executable") : ""
                                if (m.kind === "window") return m.window.icon
                                return ""
                            }
                        }
                    }

                    Column {
                        anchors.left: iconBox.right
                        anchors.leftMargin: 12
                        anchors.right: side.left
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: -1

                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            color: Theme.textColor
                            font {
                                family: Theme.font
                                pixelSize: row.modelData.kind === "calc" ? Theme.fontSize + 2 : Theme.fontSize - 2
                                bold: row.modelData.kind === "calc"
                            }
                            text: {
                                const m = row.modelData
                                if (m.kind === "app") return m.app.name
                                if (m.kind === "window") return m.window.title
                                if (m.kind === "calc") return MAppLauncher.formatNumber(m.value)
                                return "Search the web for “" + m.text + "”"
                            }
                        }
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            visible: text !== ""
                            color: Qt.lighter(Theme.backgroundColor, 4)
                            font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                            text: {
                                const m = row.modelData
                                if (m.kind === "app") return m.app.detail
                                if (m.kind === "window") return m.window.appName
                                if (m.kind === "calc") return m.expression + " ="
                                return "DuckDuckGo"
                            }
                        }
                    }

                    // Where the window lives, like the screencast picker.
                    Rectangle {
                        id: side
                        readonly property var win: row.modelData.kind === "window" ? row.modelData.window : null
                        visible: win !== null
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: visible ? sideText.implicitWidth + 16 : 0
                        height: 22
                        radius: 7
                        color: Qt.alpha(Theme.textColor, 0.06)

                        Text {
                            id: sideText
                            anchors.centerIn: parent
                            text: side.win
                                ? (side.win.output ? side.win.output + " · " + side.win.workspace
                                                   : "ws " + side.win.workspace)
                                : ""
                            color: row.active ? Theme.brighterBlue : Theme.textColorSecondary
                            font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                        }
                    }

                    MouseArea {
                        id: rowArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: MAppLauncher.selected = row.index
                        onClicked: view.activate(row.index)
                    }
                }
            }

            Column {
                anchors.centerIn: parent
                spacing: 6
                visible: view.results.length === 0

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Icons.get("magnifyingglass")
                    color: Qt.lighter(Theme.backgroundColor, 4)
                    font { family: Theme.iconFont; pixelSize: Theme.fontSizeBig }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "No results for “" + MAppLauncher.query + "”"
                    color: Qt.lighter(Theme.backgroundColor, 4)
                    font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.backgroundColor }

        // ---- footer: open / navigate / close --------------------------------
        Item {
            width: parent.width
            height: 40

            // Primary action, styled like the pickers' primary button.
            Row {
                id: action
                anchors.left: parent.left
                anchors.leftMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                height: 24
                width: parent.width - hints.width - 24

                KeyCap {
                    id: enterCap
                    symbol: "arrow.turn.down.left"
                    primary: true
                    hot: actionArea.containsMouse
                }
                Text {
                    width: action.width - enterCap.width - action.spacing
                    height: 24
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    text: view.actionText
                    color: actionArea.containsMouse ? Theme.brighterBlue : Theme.textColor
                    font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true }
                }
            }

            MouseArea {
                id: actionArea
                anchors.fill: action
                anchors.margins: -4
                hoverEnabled: true
                enabled: view.current !== null
                cursorShape: Qt.PointingHandCursor
                onClicked: view.activate(MAppLauncher.selected)
            }

            // Key hints, same keycap style as the choosers.
            Row {
                id: hints
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                spacing: 16

                Row {
                    height: 24
                    spacing: 6
                    KeyCap { label: "↑↓" }
                    Text {
                        height: 24
                        verticalAlignment: Text.AlignVCenter
                        text: "navigate"
                        color: Qt.lighter(Theme.backgroundColor, 4)
                        font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                    }
                }

                Item {
                    id: closeHint
                    height: 24
                    width: closeRow.implicitWidth

                    Row {
                        id: closeRow
                        height: parent.height
                        spacing: 6
                        KeyCap {
                            label: "esc"
                            hot: closeArea.containsMouse
                        }
                        Text {
                            height: 24
                            verticalAlignment: Text.AlignVCenter
                            text: "close"
                            color: closeArea.containsMouse ? Theme.textColor : Qt.lighter(Theme.backgroundColor, 4)
                            font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                        }
                    }

                    MouseArea {
                        id: closeArea
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Island.close("appLauncher")
                    }
                }
            }
        }
    }

    // Rounded key hint, matching the file chooser's search keycap.
    component KeyCap: Rectangle {
        id: cap
        property string label
        property string symbol: ""
        property bool primary: false
        property bool hot: false

        width: Math.max(24, capText.implicitWidth + 14)
        height: 24
        radius: 8
        color: primary
            ? (hot ? Qt.lighter(Theme.accentBackground, 1.6) : Theme.accentBackground)
            : (hot ? Qt.lighter(Theme.backgroundColor, 1.6) : Qt.darker(Theme.backgroundColor, 1.2))
        border.width: 2
        border.color: primary ? Theme.blue : Theme.border
        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        Text {
            id: capText
            anchors.centerIn: parent
            text: cap.symbol !== "" ? Icons.get(cap.symbol) : cap.label
            color: cap.primary ? Theme.brighterBlue : Qt.lighter(Theme.backgroundColor, 4)
            font {
                family: cap.symbol !== "" ? Theme.iconFont : Theme.font
                pixelSize: cap.symbol !== "" ? Theme.fontSize - 2 : Theme.fontSize - 5
            }
        }
    }
}
