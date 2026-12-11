import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import qs.bar

PanelWindow {
    id: qaWindow
    visible: Island.shaking
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    anchors { top: true; right: true; bottom: true; left: true; }
    exclusiveZone: ExclusionMode.Ignore
    color: "transparent"

    property real menuX: 0
    property real menuY: 0
    property bool placed: false

    onVisibleChanged: if (!visible) placed = false

    function place(x, y) {
        if (placed) return 
        menuX = Math.min(x + 25, width - menu.width)
        menuY = Math.min(y, height - menu.height)
        placed = true
    }

    DropArea {
        anchors.fill: parent

        onEntered: (drag) => {
            if (!drag.hasUrls) 
                return

            drag.accept(Qt.CopyAction)
            qaWindow.place(drag.x, drag.y)
        }
        onPositionChanged: (drag) => {
            if (drag.hasUrls) 
                qaWindow.place(drag.x, drag.y)
        }
        onDropped: (drop) => {
            drop.accept(Qt.CopyAction)
        }
    }

    Rectangle {
        id: menu
        visible: qaWindow.placed
        width: 100
        height: 200
        x: qaWindow.menuX
        y: qaWindow.menuY
        color: "#000000"
    }
}