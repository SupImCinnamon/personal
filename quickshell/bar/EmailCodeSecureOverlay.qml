import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.bar
import qs.utils
import qs.modules
import qs.components.expanded.subcomponents

// A tiny layer-shell surface that contains only the revealed code card.  It
// exists on top of the normal island, is exactly card-sized, and has a
// dedicated namespace so niri can block it from screen captures without
// hiding the rest of the island.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: secureWindow
        required property var modelData
        screen: modelData

        readonly property int panelWidth: Island.spec("emailCode")?.expanded.width ?? 520
        readonly property bool showing: MEmailCode.secureOverlayActive
            && Island.expanded && Island.shown === "emailCode"

        visible: showing
        color: "transparent"
        anchors.top: true
        anchors.left: true
        // niri places layer surfaces inside the output's usable area, which
        // already starts below the island's exclusive zone.  Subtract that
        // reserve so the secure card lines up with the masked card.
        margins.top: Math.max(0, MEmailCode.cardY - Config.reservedSpace)
        margins.left: Math.round((modelData.width - panelWidth) / 2) + MEmailCode.cardX
        implicitWidth: MEmailCode.cardWidth
        implicitHeight: MEmailCode.cardHeight
        exclusiveZone: ExclusionMode.Ignore

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-email-code"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        mask: Region { item: card }

        CodeCard {
            id: card
            anchors.fill: parent
            displayCode: secureWindow.showing ? MEmailCode.codeGrouped : ""
            revealed: secureWindow.showing
            label: "Visible for 12s"
        }

        MouseArea {
            anchors.fill: parent
            onClicked: MEmailCode.hideCode()
        }
    }
}
