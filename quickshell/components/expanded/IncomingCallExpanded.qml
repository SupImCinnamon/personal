import QtQuick
import Quickshell.Widgets
import qs.utils
import qs.components.bridges

Item {
    anchors.fill: parent
    anchors.leftMargin: 12
    ClippingRectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: 45
        height: 45
        radius: 25

        Image {
            fillMode: Image.PreserveAspectCrop
            width: 45
            height: 45
            sourceSize.width: 90
            sourceSize.height: 90
            smooth: true
            mipmap: true
            source: DiscordBridge.incoming?.avatar ?? ""
        }
    }
    Column {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 55

        Text {
            text: "Discord"
            color: Theme.textColorSecondary
            font { 
                family: Theme.font
                pixelSize: Theme.fontSize - 4
            }
        }
        Text {
            text: DiscordBridge.incoming?.name ?? ""
            width: 150
            color: Theme.textColor
            elide: Text.ElideRight
            font { 
                family: Theme.font; 
                pixelSize: Theme.fontSize; 
                bold: true 
            }
        }
    }
    Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.rightMargin: 12
        spacing: 12
        Rectangle {
            width: 40
            height: 40
            radius: width / 2
            color: Theme.red
            scale: declineHovered.hovered ? 1.06 : 1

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
                    pixelSize: Theme.fontSize + 4; 
                    bold: false
                }
            }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    DiscordBridge.send("decline")
                }
            }
            HoverHandler {
                id: declineHovered
            }
        }
        Rectangle {
            width: 40
            height: 40
            radius: width / 2
            color: Theme.green
            scale: acceptHovered.hovered ? 1.06 : 1

            Behavior on scale {
                NumberAnimation {
                    duration: 150
                }
            }

            Text {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: 1
                text: Icons.symbols["phone.fill"]
                color: Theme.textColor
                font { 
                    family: Theme.iconFont; 
                    pixelSize: Theme.fontSize + 4; 
                    bold: false
                }
            }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    DiscordBridge.send("accept")
                }
            }
            HoverHandler {
                id: acceptHovered
            }
        }
    }
}