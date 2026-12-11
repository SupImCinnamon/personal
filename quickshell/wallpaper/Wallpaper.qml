import QtQuick
import Quickshell
import Quickshell.Wayland

Variants {
    model: Quickshell.screens
    PanelWindow {
        anchors { top: true; right: true; bottom: true; left: true; }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        required property var modelData
        screen: modelData

        Image {
            id: backgroundImage
            source: "file:///home/cinnamon/Pictures/Wallpapers/voyager-10.jpg"
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: modelData.width
            sourceSize.height: modelData.height
            asynchronous: true
            smooth: true
            cache: false
        }
    }
}