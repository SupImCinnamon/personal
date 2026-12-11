import QtQuick
import qs.utils
import qs.modules

Item {
    id: root
    signal closed()

    focus: true
    Keys.onEscapePressed: root.closed()
    onVisibleChanged: if (visible) forceActiveFocus()

    Rectangle {
        anchors.fill: parent
        radius: 20
        color: Qt.alpha(Theme.pillColor, 0.97)
        border.width: 1
        border.color: Qt.alpha(Theme.accent, 0.25)
    }

    Column {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 12

        Item {
            width: parent.width
            height: 28
            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "Settings"
                color: Theme.textColor
                font { family: Theme.font; pixelSize: Theme.fontSize + 2; bold: true }
            }
            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: Icons.get("xmark")
                color: closeArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 2 }
                MouseArea {
                    id: closeArea
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.closed()
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.border }

        // ---- participants ------------------------------------------------
        Text {
            text: "PARTICIPANTS"
            color: Theme.textColorDisabled
            font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true; letterSpacing: 0.5 }
        }

        Row {
            width: parent.width
            height: 34
            spacing: 10
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Icons.get("sparkles")
                color: Theme.brighterBlue
                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 180
                text: MAssistant.generalName + " · general"
                color: Theme.textColor
                font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 260
                text: "Always present"
                color: Theme.textColorSecondary
                font { family: Theme.font; pixelSize: Theme.fontSize - 6 }
            }
        }

        Row {
            width: parent.width
            height: 34
            spacing: 10
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Icons.get("chevron.left.forwardslash.chevron.right")
                color: Theme.accentSecondary
                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 180
                text: MAssistant.specialistName + " · coding specialist"
                color: Theme.textColor
                font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
            }
            Rectangle {
                width: 54
                height: 24
                radius: 12
                anchors.verticalCenter: parent.verticalCenter
                color: MAssistant.specialistEnabled ? Theme.accentBackground : Theme.backgroundColorSecondary
                border.width: 1
                border.color: MAssistant.specialistEnabled ? Qt.alpha(Theme.accent, 0.6) : Theme.border
                Text {
                    anchors.centerIn: parent
                    text: MAssistant.specialistEnabled ? "On" : "Off"
                    color: MAssistant.specialistEnabled ? Theme.brighterBlue : Theme.textColorSecondary
                    font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: MAssistant.toggleSpecialist()
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.border }

        // ---- voice -------------------------------------------------------
        Text {
            text: "VOICE"
            color: Theme.textColorDisabled
            font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true; letterSpacing: 0.5 }
        }

        Row {
            width: parent.width
            height: 30
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 230
                text: "Voice replies and transcription"
                color: Theme.textColor
                font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
            }
            Rectangle {
                width: 54
                height: 24
                radius: 12
                anchors.verticalCenter: parent.verticalCenter
                color: (MAssistant.config?.voice?.enabled ?? true) ? Theme.accentBackground : Theme.backgroundColorSecondary
                border.width: 1
                border.color: (MAssistant.config?.voice?.enabled ?? true) ? Qt.alpha(Theme.accent, 0.6) : Theme.border
                Text {
                    anchors.centerIn: parent
                    text: (MAssistant.config?.voice?.enabled ?? true) ? "On" : "Off"
                    color: (MAssistant.config?.voice?.enabled ?? true) ? Theme.brighterBlue : Theme.textColorSecondary
                    font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: MAssistant.setConfig({ voice: { enabled: !(MAssistant.config?.voice?.enabled ?? true) } })
                }
            }
            Item { width: parent.width - 230 - 54 - 20; height: 1 }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "CPU · " + ((MAssistant.config?.voice?.stt_model) || "base.en")
                color: Theme.textColorDisabled
                font { family: Theme.font; pixelSize: Theme.fontSize - 7 }
            }
        }

        Row {
            width: parent.width
            height: 30
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 230
                text: "Speak Coda's answers aloud"
                color: Theme.textColor
                font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
            }
            Rectangle {
                width: 54
                height: 24
                radius: 12
                anchors.verticalCenter: parent.verticalCenter
                color: (MAssistant.config?.voice?.speak_specialist ?? true) ? Theme.accentBackground : Theme.backgroundColorSecondary
                border.width: 1
                border.color: (MAssistant.config?.voice?.speak_specialist ?? true) ? Qt.alpha(Theme.accent, 0.6) : Theme.border
                Text {
                    anchors.centerIn: parent
                    text: (MAssistant.config?.voice?.speak_specialist ?? true) ? "On" : "Off"
                    color: (MAssistant.config?.voice?.speak_specialist ?? true) ? Theme.brighterBlue : Theme.textColorSecondary
                    font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: MAssistant.setConfig({ voice: { speak_specialist: !(MAssistant.config?.voice?.speak_specialist ?? true) } })
                }
            }
            Item { width: parent.width - 230 - 54 - 20; height: 1 }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Test"
                color: testArea.containsMouse ? Theme.brighterBlue : Theme.accentSecondary
                font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true }
                MouseArea {
                    id: testArea
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: MAssistant.say("Hello, this is " + MAssistant.generalName + ".", "iris")
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.border }

        // ---- models ------------------------------------------------------
        Text {
            text: "MODELS"
            color: Theme.textColorDisabled
            font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true; letterSpacing: 0.5 }
        }

        Text {
            width: parent.width
            text: "General: " + (MAssistant.config?.general?.model || "—")
                  + " · context " + (MAssistant.config?.general?.ctx || "—")
            color: Theme.textColorSecondary
            elide: Text.ElideRight
            font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
        }
        Text {
            width: parent.width
            text: "Specialist: " + (MAssistant.config?.specialist?.model || "—")
                  + " · " + ((MAssistant.config?.specialist?.ngl || 0) > 0 ? "GPU" : "CPU")
            color: Theme.textColorSecondary
            elide: Text.ElideRight
            font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
        }

        Row {
            width: parent.width
            height: 30
            spacing: 10
            Rectangle {
                width: 120
                height: 28
                radius: 8
                color: unloadArea.containsMouse ? Theme.backgroundColorSecondary : Theme.backgroundColor
                border.width: 1
                border.color: Theme.border
                Text {
                    anchors.centerIn: parent
                    text: "Unload models"
                    color: Theme.textColorSecondary
                    font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true }
                }
                MouseArea {
                    id: unloadArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: MAssistant.unloadModels()
                }
            }
            Rectangle {
                width: 120
                height: 28
                radius: 8
                color: statusArea.containsMouse ? Theme.backgroundColorSecondary : Theme.backgroundColor
                border.width: 1
                border.color: Theme.border
                Text {
                    anchors.centerIn: parent
                    text: "Refresh status"
                    color: Theme.textColorSecondary
                    font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true }
                }
                MouseArea {
                    id: statusArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: MAssistant.loadModels()
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.border }

        Row {
            width: parent.width
            height: 30
            spacing: 10
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 180
                text: "Assistant backend"
                color: Theme.textColor
                font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 300
                text: MAssistant.backendRunning ? "Running" : "Stopped"
                color: MAssistant.backendRunning ? Theme.green : Theme.textColorDisabled
                font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true }
            }
            Rectangle {
                width: 80
                height: 26
                radius: 8
                anchors.verticalCenter: parent.verticalCenter
                color: backendArea.containsMouse ? Theme.backgroundColorSecondary : Theme.backgroundColor
                border.width: 1
                border.color: MAssistant.backendRunning ? Qt.alpha(Theme.red, 0.5) : Qt.alpha(Theme.accent, 0.5)
                Text {
                    anchors.centerIn: parent
                    text: MAssistant.backendRunning ? "Stop" : "Start"
                    color: MAssistant.backendRunning ? Theme.red : Theme.brighterBlue
                    font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true }
                }
                MouseArea {
                    id: backendArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: MAssistant.backendRunning ? MAssistant.stopBackend() : MAssistant.start()
                }
            }
        }

        Item { width: parent.width; height: 6 }

        Text {
            width: parent.width
            text: "Backend: " + MAssistant.serverBaseUrl + (MAssistant.serverOwned ? " (managed)" : " (external)")
            color: Theme.textColorDisabled
            font { family: Theme.font; pixelSize: Theme.fontSize - 7 }
        }
        Text {
            width: parent.width
            text: "Data: ~/.local/share/iris · Config: ~/.config/iris"
            color: Theme.textColorDisabled
            font { family: Theme.font; pixelSize: Theme.fontSize - 7 }
        }
    }
}
