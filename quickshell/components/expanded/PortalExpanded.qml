import QtQuick
import qs.utils
import qs.bar
import qs.modules
import qs.components.bridges
import qs.components.expanded.subcomponents

Item {
    id: view
    readonly property bool isCast: !MFileChooser.local && PortalBridge.request?.type === "screencast"
    readonly property real extraHeight: isCast ? 250 - (chooser.item?.shrink ?? 0) : 465 - Config.reservedSpace
    readonly property real extraWidth: isCast ? 300 : 325

    Loader {
        id: chooser
        anchors.fill: parent
        anchors.margins: view.isCast ? 18 : 14
        active: PortalBridge.request !== null || MFileChooser.local
        sourceComponent: view.isCast ? castChooser : fileChooser
    }

    Component {
        id: fileChooser
        FileChooser {
            onAccepted: uris => {
                const local = MFileChooser.local
                MFileChooser.finish(uris)
                if (local) Island.open("controlCenter")
            }
            onCancelled: {
                const local = MFileChooser.local
                MFileChooser.cancel()
                if (local) Island.open("controlCenter")
            }
        }
    }

    Component {
        id: castChooser
        ScreencastChooser {
            onCancelled: PortalBridge.cancel()
        }
    }
}
