import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Widgets
import qs.utils
import qs.modules
import qs.bar

// Clipboard history picker. State lives in MClipboard.
FocusScope {
    id: view

    readonly property var entries: MClipboard.visibleItems
    readonly property var current: entries[MClipboard.selected] ?? null
    readonly property var currentData: current
        ? (current.kind === "pin" ? current.pin : current.item) : null
    readonly property bool currentImage: current
        ? (current.kind === "pin" ? current.pin.kind === "image" : current.item.isImage) : false
    readonly property string currentPath: currentData?.path ?? ""
    readonly property string copiedLabel:
        current ? (MClipboard.timeLabel(MClipboard.sourceTime(current)) || "—") : ""
    readonly property string pinnedLabel:
        current && current.kind === "pin"
            ? (MClipboard.timeLabel(current.pin.addedAt) || "—") : ""
    readonly property var meta: imageMeta(currentData)

    property bool confirmClear: false

    function imageMeta(d) {
        const m = (d?.preview ?? "").match(/binary data\s+([\d.]+)\s*(B|KiB|MiB|GiB)\s+(\S+)\s+(\d+)x(\d+)/i)
        if (m) return { size: m[1] + " " + m[2], format: m[3].toUpperCase(), dims: m[4] + " × " + m[5] }
        const fmt = (d?.mime ?? "").startsWith("image/") ? d.mime.slice(6).toUpperCase() : "Image"
        return { size: "", format: fmt, dims: "" }
    }

    function rowTitle(row) {
        const d = row.entry
        const img = row.isPin ? d.kind === "image" : d.isImage
        if (img) {
            const m = (d.preview ?? "").match(/(\d+)x(\d+)/)
            return m ? "Image · " + m[1] + "×" + m[2] : "Image"
        }
        return d.preview || "(empty)"
    }

    function currentText() {
        if (!current) return ""
        if (current.kind === "pin")
            return current.pin.kind === "text" ? (current.pin.text ?? "") : ""
        return current.item.isImage ? "" : (current.item.preview ?? "")
    }

    function copySelected() {
        if (!current) return
        MClipboard.copyIndex(MClipboard.selected)
        Island.close("clipboard")
    }

    anchors.fill: parent

    Component.onCompleted: {
        MClipboard.open = true
        field.forceActiveFocus()
    }
    Component.onDestruction: MClipboard.open = false

    Timer {
        id: clearTimer
        interval: 3000
        onTriggered: view.confirmClear = false
    }

    // Swallow clicks on empty space; otherwise they reach the island and close it.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    }

    Column {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 8

        // ---- header --------------------------------------------------------
        Row {
            width: parent.width
            height: 40
            spacing: 10

            Rectangle {
                id: chip
                width: chipContent.implicitWidth + 24
                height: 30
                radius: 15
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.darkBlue
                border.color: Theme.blue
                border.width: 1

                Row {
                    id: chipContent
                    anchors.centerIn: parent
                    spacing: 7

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Icons.get("list.clipboard.fill")
                        color: Theme.brighterBlue
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Clipboard"
                        color: Theme.brighterBlue
                        font { family: Theme.font; pixelSize: Theme.fontSize - 4; bold: true }
                    }
                }
            }

            TextField {
                id: field
                width: parent.width - chip.width - clearButton.width - parent.spacing * 2
                height: 40
                anchors.verticalCenter: parent.verticalCenter
                text: MClipboard.query
                placeholderText: "Search clipboard…"
                color: Theme.textColor
                placeholderTextColor: Qt.alpha(Theme.textColor, 0.5)
                font { family: Theme.font; pixelSize: Theme.fontSize - 1 }
                leftPadding: 40
                rightPadding: 16
                selectByMouse: true

                onTextEdited: MClipboard.query = text
                onAccepted: view.copySelected()
                Keys.onDownPressed: event => { MClipboard.move(1); event.accepted = true }
                Keys.onUpPressed: event => { MClipboard.move(-1); event.accepted = true }
                Keys.onEscapePressed: event => { Island.close("clipboard"); event.accepted = true }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_P && (event.modifiers & Qt.ControlModifier)) {
                        const e = view.entries[MClipboard.selected]
                        if (e) MClipboard.togglePin(e)
                        event.accepted = true
                    }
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

            Rectangle {
                id: clearButton
                width: 30
                height: 30
                radius: 15
                anchors.verticalCenter: parent.verticalCenter
                color: view.confirmClear ? Qt.alpha(Theme.red, 0.16)
                     : clearArea.containsMouse ? Theme.backgroundColorSecondary
                     : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: Icons.get("trash.fill")
                    color: view.confirmClear ? Theme.red
                         : clearArea.containsMouse ? Theme.textColor
                         : Theme.textColorSecondary
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize }
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                }

                MouseArea {
                    id: clearArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!view.confirmClear) {
                            view.confirmClear = true
                            clearTimer.restart()
                        } else {
                            MClipboard.clearHistory()
                            view.confirmClear = false
                        }
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.backgroundColor }

        // ---- list + selected preview ---------------------------------------
        Row {
            width: parent.width
            height: parent.height - 40 - 1 - 16
            spacing: 12

            Item {
                width: parent.width - preview.width - parent.spacing
                height: parent.height

                ListView {
                    id: list
                    anchors.fill: parent
                    visible: view.entries.length > 0
                    clip: true
                    spacing: 2
                    model: view.entries
                    currentIndex: MClipboard.selected
                    boundsBehavior: Flickable.StopAtBounds

                    onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

                    section.property: "section"
                    section.delegate: Item {
                        required property string section
                        width: list.width
                        height: 22
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 3
                            text: section
                            color: Qt.lighter(Theme.backgroundColor, 4)
                            font { family: Theme.font; pixelSize: Theme.fontSize - 4; bold: true }
                        }
                    }

                    delegate: Item {
                        id: row
                        required property int index
                        required property var modelData

                        readonly property bool isPin: modelData.kind === "pin"
                        readonly property var entry: isPin ? modelData.pin : modelData.item
                        readonly property bool image: isPin ? entry.kind === "image" : entry.isImage
                        readonly property bool active: MClipboard.selected === index

                        width: list.width
                        height: 40

                        Rectangle {
                            anchors.fill: parent
                            anchors.leftMargin: 4
                            anchors.rightMargin: 4
                            radius: 8
                            color: row.active ? Theme.accentBackground
                                 : rowMouse.containsMouse ? "#14ffffff" : "transparent"
                            border.width: row.active ? 1 : 0
                            border.color: Theme.blue
                            Behavior on color { ColorAnimation { duration: 100 } }
                        }

                        // Row click sits underneath the star/trash buttons.
                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: MClipboard.selected = row.index
                            onClicked: {
                                MClipboard.copyIndex(row.index)
                                Island.close("clipboard")
                            }
                        }

                        Rectangle {
                            id: thumb
                            width: 28
                            height: 28
                            radius: 6
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            color: Qt.alpha(Theme.textColor, 0.06)

                            ClippingRectangle {
                                anchors.fill: parent
                                radius: 6
                                color: "transparent"

                                Image {
                                    anchors.fill: parent
                                    visible: row.image && row.entry.path
                                    source: row.entry.path ? "file://" + row.entry.path : ""
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize: Qt.size(64, 64)
                                    asynchronous: true
                                    cache: false
                                    smooth: true
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: !row.image || !row.entry.path
                                text: Icons.get(row.image ? "photo.fill" : "text.alignleft")
                                color: Theme.textColorSecondary
                                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
                            }
                        }

                        Text {
                            anchors.left: thumb.right
                            anchors.leftMargin: 8
                            anchors.right: rightGroup.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: view.rowTitle(row)
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.textColor
                            font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                        }

                        Row {
                            id: rightGroup
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            height: 40

                            Text {
                                width: 38
                                anchors.verticalCenter: parent.verticalCenter
                                horizontalAlignment: Text.AlignRight
                                text: MClipboard.timeLabel(MClipboard.entryTime(row.modelData))
                                color: Qt.lighter(Theme.backgroundColor, 4)
                                font { family: Theme.font; pixelSize: Theme.fontSize - 6 }
                            }

                            Item {
                                width: 22
                                height: 22
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    anchors.centerIn: parent
                                    text: Icons.get(row.isPin ? "star.fill" : "star")
                                    color: row.isPin ? Theme.orange
                                         : starArea.containsMouse ? Theme.textColor
                                         : Theme.textColorSecondary
                                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 3 }
                                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                }

                                MouseArea {
                                    id: starArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: MClipboard.togglePin(row.modelData)
                                }
                            }

                            Item {
                                width: 22
                                height: 22
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    anchors.centerIn: parent
                                    text: Icons.get("trash.fill")
                                    color: deleteArea.containsMouse ? Theme.red : Theme.textColorSecondary
                                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
                                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                }

                                MouseArea {
                                    id: deleteArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: MClipboard.deleteEntry(row.modelData)
                                }
                            }
                        }
                    }
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 8
                    visible: view.entries.length === 0

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Icons.get("list.clipboard.fill")
                        color: Qt.lighter(Theme.backgroundColor, 4)
                        font { family: Theme.iconFont; pixelSize: Theme.fontSizeBig }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: MClipboard.status === "loading" ? "Loading clipboard…"
                            : MClipboard.status === "error" ? "Couldn't read clipboard history"
                            : MClipboard.query.trim() !== "" ? "No matches for “" + MClipboard.query.trim() + "”"
                            : "Clipboard is empty"
                        color: Qt.lighter(Theme.backgroundColor, 4)
                        font { family: Theme.font; pixelSize: Theme.fontSize - 3 }
                    }
                }

                // Subtle fade so the cut-off row reads as "there's more below".
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 26
                    visible: opacity > 0
                    opacity: list.contentHeight > list.height && !list.atYEnd ? 1 : 0
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0) }
                        GradientStop { position: 1; color: Theme.pillColor }
                    }
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }
            }

            // ---- selected item preview -------------------------------------
            Rectangle {
                id: preview
                width: 200
                height: parent.height
                radius: 12
                color: Theme.backgroundColor

                Column {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8
                    visible: view.current !== null

                    ClippingRectangle {
                        width: parent.width
                        height: 128
                        radius: 8
                        color: Qt.alpha(Theme.textColor, 0.06)
                        visible: view.currentImage

                        Image {
                            anchors.fill: parent
                            source: view.currentPath ? "file://" + view.currentPath : ""
                            fillMode: Image.PreserveAspectFit
                            sourceSize: Qt.size(400, 256)
                            asynchronous: true
                            cache: false
                            smooth: true
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: view.currentPath === ""
                            text: Icons.get("photo.fill")
                            color: Theme.textColorSecondary
                            font { family: Theme.iconFont; pixelSize: Theme.fontSizeBig }
                        }
                    }

                    Text {
                        width: parent.width
                        height: 128
                        visible: !view.currentImage
                        text: view.currentText() || "(empty)"
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        maximumLineCount: 7
                        elide: Text.ElideRight
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                    }

                    Text {
                        width: parent.width
                        text: view.currentImage ? view.meta.format : "Text"
                        elide: Text.ElideRight
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true }
                    }

                    Text {
                        width: parent.width
                        visible: view.currentImage && (view.meta.dims !== "" || view.meta.size !== "")
                        elide: Text.ElideRight
                        text: [view.meta.dims, view.meta.size].filter(x => x !== "").join(" · ")
                        color: Qt.lighter(Theme.backgroundColor, 4)
                        font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                    }

                    Text {
                        width: parent.width
                        visible: view.current?.kind === "pin"
                        elide: Text.ElideRight
                        text: "Pinned " + view.pinnedLabel
                        color: Qt.lighter(Theme.backgroundColor, 4)
                        font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                    }

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: "Copied " + view.copiedLabel
                        color: Qt.lighter(Theme.backgroundColor, 4)
                        font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                    }
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 8
                    visible: view.current === null

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Icons.get("list.clipboard.fill")
                        color: Qt.lighter(Theme.backgroundColor, 4)
                        font { family: Theme.iconFont; pixelSize: Theme.fontSizeBig }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Select an item"
                        color: Qt.lighter(Theme.backgroundColor, 4)
                        font { family: Theme.font; pixelSize: Theme.fontSize - 3 }
                    }
                }
            }
        }
    }
}
