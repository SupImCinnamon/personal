import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import qs.utils
import qs.modules
// Views are loaded by URL (see viewUrl), which Quickshell's import scanner can't
// follow. Importing their folders here makes it scan them, so the qs.* modules
// they import (e.g. qs.components.expanded.subcomponents) get registered.
import qs.components.compact
import qs.components.expanded
import qs.components.bubble

pragma ComponentBehavior: Bound

// One island per screen. All of them render the shared `Island` state, so they mirror.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: barWindow
        required property var modelData
        screen: modelData

        // View files are found by convention, see the comment at the top of Island.qml.
        function viewUrl(id, kind) {
            const cap = s => s.charAt(0).toUpperCase() + s.slice(1)
            return Qt.resolvedUrl("../components/" + kind + "/" + cap(id) + cap(kind) + ".qml")
        }

        // Calls an optional hook on the current view, if it has one.
        function callView(name, ...args) {
            const v = contentLoader.item
            if (v && typeof v[name] === "function") v[name](...args)
        }

        WlrLayershell.layer: (Island.primary === "notification" || Island.primary === "portal" || Island.pinned)
            ? WlrLayer.Overlay : WlrLayer.Top
        WlrLayershell.keyboardFocus: {
            if (!Island.expanded) return WlrKeyboardFocus.None
            switch (Island.shown) {
            case "assistant":   return WlrKeyboardFocus.Exclusive
            case "emailCode":   return WlrKeyboardFocus.OnDemand
            case "portal":
            case "appLauncher":
            case "vault":
            case "clipboard":  return WlrKeyboardFocus.Exclusive
            case "controlCenter":
                return MNetwork.pendingNetwork ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            default:            return WlrKeyboardFocus.None
            }
        }
        anchors.top: true
        margins.top: Config.topMargin
        exclusiveZone: Config.reservedSpace
        color: "transparent"

        implicitWidth: Island.maxSize.width + Config.overshoot
        implicitHeight: Island.maxSize.height + Config.overshoot

        mask: Region {
            item: pill
            regions: [ Region { item: bubble } ]
        }

        Rectangle {
            id: pill
            readonly property bool hoverGrow: Island.hovered && !Island.expanded
            readonly property real extraWidth: contentLoader.item?.extraWidth ?? 0
            readonly property real extraHeight: contentLoader.item?.extraHeight ?? 0

            width: Island.size.width + extraWidth + (hoverGrow ? Config.hoverGrowW : 0)
            height: Island.size.height + extraHeight + (hoverGrow ? Config.hoverGrowH : 0)
            x: (parent.width - width) / 2
            radius: Math.min(height / 2, 34)
            color: Theme.pillColor


            Behavior on width  { SpringAnimation { spring: 4; damping: 0.38; epsilon: 0.5 } }
            Behavior on height { SpringAnimation { spring: 4; damping: 0.38; epsilon: 0.5 } }

            DropArea {
                id: pillDrop
                anchors.fill: parent

                onEntered: drag => {
                    drag.accept(Qt.CopyAction)
                    if (Island.panel !== "assistant") MDragDrop.enter(drag)
                    barWindow.callView("dragMoved", pillDrop, drag.x, drag.y)
                }
                onPositionChanged: drag => barWindow.callView("dragMoved", pillDrop, drag.x, drag.y)
                onExited: {
                    barWindow.callView("dragLeft")
                    MDragDrop.leave()
                }
                onDropped: drop => {
                    drop.accept(Qt.CopyAction)
                    barWindow.callView("dropped", pillDrop, drop.x, drop.y, drop.urls, drop.text)
                    MDragDrop.drop()
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onContainsMouseChanged: Island.hovered = containsMouse
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) Island.open("controlCenter")
                    else if (mouse.button === Qt.MiddleButton) Island.pinned = !Island.pinned
                    else Island.click()
                }
            }

            // The view never moves or resizes while the pill springs: it sits at a
            // fixed, whole-pixel position in window space at its final size, is
            // rendered 1:1 into a layer, and only the rounded mask follows the
            // pill. (ClippingRectangle re-rendered it into a texture sized to the
            // animating pill at a sub-pixel offset every frame, which shook.)
            Item {
                id: contentFrame
                width: Island.size.width + (contentLoader.item?.extraWidth ?? 0)
                height: Island.size.height + (contentLoader.item?.extraHeight ?? 0)
                // Window-space x is constant; subtract the pill's moving x.
                x: Math.round((barWindow.width - width) / 2) - pill.x

                layer.enabled: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: pillMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }

                Loader {
                    id: contentLoader
                    anchors.fill: parent
                    source: barWindow.viewUrl(Island.shown, Island.showExpanded ? "expanded" : "compact")
                }
            }

            // The pill's shape in contentFrame's coordinates, used as the mask.
            Item {
                id: pillMask
                width: contentFrame.width
                height: contentFrame.height
                layer.enabled: true
                visible: false

                Rectangle {
                    x: -contentFrame.x
                    width: pill.width
                    height: pill.height
                    radius: pill.radius
                    antialiasing: true
                }
            }

            // Third slot: an activity that got neither the pill nor the bubble
            // (e.g. a screen share during a call with media playing) outlines the pill.
            Rectangle {
                anchors.fill: parent
                radius: pill.radius
                color: "transparent"
                border.width: 2
                border.color: Island.outline.a > 0 ? Island.outline : "transparent"
                opacity: Island.outline.a > 0 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 300 } }
            }
        }

        Rectangle {
            id: bubble
            readonly property bool shown: Island.secondary !== "" && !Island.expanded
            readonly property int diameter: bubbleArea.containsMouse ? 32 : 30

            width: diameter
            height: diameter
            radius: 16
            color: Theme.pillColor
            anchors.left: pill.right
            anchors.leftMargin: shown ? 6 : -width - 60
            enabled: shown
            z: -1

            Behavior on anchors.leftMargin { SpringAnimation { spring: 4; damping: 0.38; epsilon: 0.5 } }
            Behavior on width  { SpringAnimation { spring: 4; damping: 0.38; epsilon: 0.5 } }
            Behavior on height { SpringAnimation { spring: 4; damping: 0.38; epsilon: 0.5 } }

            MouseArea {
                id: bubbleArea
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) Island.open("controlCenter")
                    else if (mouse.button === Qt.MiddleButton) Island.pinned = !Island.pinned
                    else Island.clickBubble()
                }
            }

            Loader {
                anchors.fill: parent
                source: Island.secondary ? barWindow.viewUrl(Island.secondary, "bubble") : ""
            }
        }
    }
}
