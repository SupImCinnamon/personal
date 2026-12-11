import QtQuick
import Quickshell.Widgets
import qs.utils
import qs.components.bridges

Item {
    anchors.fill: parent
    Column {
        anchors.centerIn: parent
        spacing: 15
        
        Item {
            width: parent.width
            height: 50
            Row {
                width: parent.width
                height: parent.height
                spacing: 10
                ClippingRectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 40
                    height: 40
                    radius: width / 2
                    color: "transparent"

                    // Server/DM picture, or the Discord icon when there isn't one
                    // (or it fails to load).
                    Image {
                        id: avatar
                        readonly property string fallback: Util.appInfo("discord").icon
                        fillMode: Image.PreserveAspectCrop
                        width: 40
                        height: 40
                        sourceSize.width: 80
                        sourceSize.height: 80
                        smooth: true
                        mipmap: true
                        source: {
                            const url = DiscordBridge.call?.avatar ?? ""
                            return url && !failed ? url : fallback
                        }
                        property bool failed: false
                        onStatusChanged: if (status === Image.Error && source.toString() !== fallback) failed = true
                        Connections {
                            target: DiscordBridge
                            function onCallChanged() { avatar.failed = false }
                        }
                    }
                }
                Column {
                    spacing: 0
                    height: 40
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        id: callText
                        width: 150
                        text: DiscordBridge.call?.name
                        color: Theme.textColor
                        elide: Text.ElideRight
                        font { 
                            family: Theme.font
                            pixelSize: Theme.fontSize
                            bold: true
                        }
                    }
                    Text {
                        text: "Discord"
                        color: Theme.textColorSecondary
                        elide: Text.ElideRight
                        font { 
                            family: Theme.font
                            pixelSize: Theme.fontSize - 2
                            bold: true
                        }
                    }
                }
                
            }
            Item {
                height: parent.height
                implicitWidth: durationText.implicitWidth
                anchors.right: parent.right
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    id: durationText
                    text: DiscordBridge.durationText
                    color: Theme.green
                    font { 
                        family: Theme.font
                        pixelSize: Theme.fontSize - 2
                        bold: true
                    }
                }
            }
        }
        Row {
            spacing: 15
            Rectangle {
                width: 46
                height: 46
                radius: width / 2
                color: Theme.backgroundColor
                scale: muteHover.hovered ? 1.06 : 1

                Behavior on scale {
                    NumberAnimation {
                        duration: 150
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: DiscordBridge.call?.muted ? Icons.symbols["microphone.slash.fill"] : Icons.symbols["microphone.fill"]
                    color: DiscordBridge.call?.muted ? Qt.lighter(Theme.red, 1.06) : Theme.textColor
                    font {
                        family: Theme.iconFont
                        pixelSize: Theme.fontSize + 4
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: 150
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        DiscordBridge.send("toggleMute") 
                    }
                }
                HoverHandler {
                    id: muteHover
                }
            }
            Rectangle {
                width: 46
                height: 46
                radius: width / 2
                color: Theme.backgroundColor
                scale: deafenHover.hovered ? 1.06 : 1

                Behavior on scale {
                    NumberAnimation {
                        duration: 150
                    }
                }

                Text {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -1
                    text: DiscordBridge.call?.deafened ? Icons.symbols["headphones.slash"] : Icons.symbols["headphones"]
                    color: DiscordBridge.call?.deafened ? Qt.lighter(Theme.red, 1.06) : Theme.textColor
                    font {
                        family: Theme.iconFont
                        pixelSize: Theme.fontSize + 4
                    }
                    Behavior on color {
                        ColorAnimation {
                            duration: 150
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        DiscordBridge.send("toggleDeafen") 
                    }
                }
                HoverHandler {
                    id: deafenHover
                }
            }
            Rectangle {
                width: 46
                height: 46
                radius: width / 2
                color: Theme.backgroundColor
                scale: cameraHover.hovered ? 1.06 : 1

                Behavior on scale {
                    NumberAnimation {
                        duration: 150
                    }
                }

                Text {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: 0
                    text: Icons.symbols["video.fill"]
                    color: Theme.textColor
                    font {
                        family: Theme.iconFont
                        pixelSize: Theme.fontSize + 2
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {

                    }
                }
                HoverHandler {
                    id: cameraHover
                }
            }
            Rectangle {
                width: 46
                height: 46
                radius: width / 2
                color: Theme.backgroundColor
                scale: screenshareHover.hovered ? 1.06 : 1

                Behavior on scale {
                    NumberAnimation {
                        duration: 150
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: DiscordBridge.screensharing ? Icons.symbols["rectangle.on.rectangle.slash.fill"] : Icons.symbols["rectangle.fill.on.rectangle.fill"]
                    color: Theme.textColor
                    font {
                        family: Theme.iconFont
                        pixelSize: Theme.fontSize + 2
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        DiscordBridge.screensharing ? DiscordBridge.send("stopStream") : DiscordBridge.send("startStream")
                    }
                }
                HoverHandler {
                    id: screenshareHover
                }
            }
            Rectangle {
                width: 46
                height: 46
                radius: width / 2
                color: Theme.red
                scale: hangUpHover.hovered ? 1.06 : 1

                Behavior on scale {
                    NumberAnimation {
                        duration: 150
                    }
                }

                Text {
                    id: phoneIcon
                    anchors.centerIn: parent
                    text: Icons.symbols["phone.down.fill"]
                    color: Theme.textColor
                    font { 
                        family: Theme.iconFont; 
                        pixelSize: Theme.fontSize + 8; 
                        bold: false
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        DiscordBridge.send("hangup")
                    }
                }
                HoverHandler {
                    id: hangUpHover
                }
            }
        }
    }
}