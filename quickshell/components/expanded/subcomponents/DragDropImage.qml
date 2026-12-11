import QtQuick
import qs.utils
import qs.modules

// Action tiles shown while dragging files over the island.
// All state lives in MDragDrop; this view only draws it and hit-tests the cursor.
Column {
    id: content

    readonly property real extraHeight: MDragDrop.chipsOpen ? 40 + spacing : 0

    anchors.fill: parent
    anchors.margins: 20
    spacing: 15

    // Called by the island's DropArea.
    function dragMoved(src, x, y) {
        MDragDrop.hover(hitTest(src, x, y))
    }

    function hitTest(src, x, y) {
        const inside = item => item && item.contains(item.mapFromItem(src, x, y))
        for (let i = 0; i < tiles.count; i++)
            if (inside(tiles.itemAt(i))) return { kind: "action", id: MDragDrop.actions[i].id }
        if (MDragDrop.chipsOpen)
            for (let i = 0; i < chips.count; i++)
                if (inside(chips.itemAt(i))) return { kind: "format", id: MDragDrop.formats[i].id }
        return { kind: "none", id: "" }
    }

    Row {
        spacing: 10

        Rectangle {
            width: 40
            height: 40
            radius: 12
            color: Theme.backgroundColor

            Text {
                anchors.centerIn: parent
                text: ({ image: Icons.image, video: Icons.video, folder: Icons.folder })[MDragDrop.fileType] ?? ""
                color: Theme.textColor
                font.family: Theme.iconFont
                font.pixelSize: Theme.fontSize + 6
            }
        }

        Column {
            Text {
                text: MDragDrop.count > 1 ? MDragDrop.name + " +" + (MDragDrop.count - 1) : MDragDrop.name
                color: Theme.textColor
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 2
            }
            Text {
                text: MDragDrop.meta
                color: Theme.textColorSecondary
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 2
            }
        }
    }

    Row {
        spacing: 15

        Repeater {
            id: tiles
            model: MDragDrop.actions

            delegate: Item {
                id: tile
                required property var modelData
                readonly property bool hot: MDragDrop.hoveredAction === modelData.id

                width: 120
                height: 75

                Rectangle {
                    anchors.fill: parent
                    radius: 16
                    color: tile.hot ? Theme.accentBackground : Theme.backgroundColor
                    scale: tile.hot ? 1.06 : 1
                    border.width: tile.hot ? 1 : 0
                    border.color: tile.hot ? Theme.accent : "transparent"

                    Behavior on scale { NumberAnimation { duration: 200 } }

                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -10
                        text: tile.modelData.icon
                        color: tile.hot ? Theme.accentSecondary : Theme.textColor
                        font.family: Theme.iconFont
                        font.pixelSize: Theme.fontSize + 4
                    }

                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: 15
                        text: tile.modelData.label
                        color: Theme.textColorSecondary
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 4
                    }
                }
            }
        }
    }

    Row {
        visible: MDragDrop.chipsOpen
        spacing: 15

        Repeater {
            id: chips
            model: MDragDrop.formats

            delegate: Item {
                id: chip
                required property var modelData
                readonly property bool hot: MDragDrop.hoveredFormat === modelData.id

                width: 120
                height: 40

                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: chip.hot ? Theme.accentBackground : Theme.backgroundColor
                    border.width: 1
                    border.color: chip.hot ? Theme.accent
                                : chip.modelData.id === MDragDrop.lastFormat ? Theme.textColorSecondary
                                : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: chip.modelData.label
                        color: chip.hot ? Theme.accentSecondary : Theme.textColor
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 2
                    }
                }
            }
        }
    }
}
