import QtQuick
import qs.utils
import qs.modules

Item {
    id: root

    readonly property string state: MAssistant.voiceState
    readonly property bool hot: state === "listening" || state === "speaking"
    readonly property string statusText: state === "listening" ? "Listening…"
        : state === "transcribing" ? "Transcribing…"
        : state === "thinking" ? "Thinking…"
        : state === "speaking" ? "Speaking…"
        : state === "muted" ? "Muted"
        : state === "idle" ? "Starting…"
        : "Voice unavailable"
    readonly property color accent: state === "speaking" ? Theme.green
        : state === "thinking" ? Theme.orange
        : state === "muted" ? Theme.textColorDisabled
        : Theme.accent

    focus: true
    Keys.onEscapePressed: MAssistant.setVoice(false)
    onVisibleChanged: if (visible) forceActiveFocus()

    Rectangle {
        anchors.fill: parent
        radius: 20
        color: Qt.alpha(Theme.pillColor, 0.94)
        border.width: 1
        border.color: Qt.alpha(Theme.accent, 0.22)
    }

    // subtle glow
    Rectangle {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -40
        width: 340
        height: 340
        radius: 170
        color: Qt.alpha(root.accent, 0.05)
    }

    Column {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 8

        // ---- header ------------------------------------------------------
        Item {
            width: parent.width
            height: 28

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Icons.get("waveform")
                    color: Theme.brighterBlue
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 3 }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Voice call"
                    color: Theme.textColor
                    font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "· " + MAssistant.generalName
                          + (MAssistant.participants.includes("coda") ? " + " + MAssistant.specialistName : "")
                    color: Theme.textColorSecondary
                    font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                }
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: Icons.get("xmark")
                color: closeArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 3 }
                MouseArea {
                    id: closeArea
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: MAssistant.setVoice(false)
                }
            }
        }

        // ---- transcript --------------------------------------------------
        Item {
            width: parent.width
            height: Math.max(0, parent.height - orbBlock.height - controls.height - 40)

            ListView {
                id: captions
                anchors.fill: parent
                clip: true
                spacing: 5
                model: MAssistant.messages
                boundsBehavior: Flickable.StopAtBounds
                onCountChanged: Qt.callLater(positionViewAtEnd)
                onContentHeightChanged: Qt.callLater(positionViewAtEnd)

                delegate: Item {
                    id: cap
                    required property string role
                    required property string speaker
                    required property string text
                    width: captions.width
                    height: (role === "user" || role === "assistant") && text !== "" ? capText.implicitHeight + 6 : 0

                    Text {
                        id: capText
                        width: parent.width
                        text: (cap.role === "user" ? "You · " : (cap.speaker === "coda" ? MAssistant.specialistName + " · " : MAssistant.generalName + " · "))
                              + cap.text.replace(/```[\s\S]*?```/g, " [code on screen] ")
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        color: cap.role === "user" ? Theme.textColorSecondary : Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                        lineHeight: 1.1
                        lineHeightMode: Text.ProportionalHeight
                    }
                }
            }
        }

        // ---- orb ---------------------------------------------------------
        Item {
            id: orbBlock
            width: parent.width
            height: 190

            Rectangle {
                id: orbOuter
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -8
                width: 150
                height: 150
                radius: 75
                color: Qt.alpha(root.accent, 0.08)
                border.width: 1
                border.color: Qt.alpha(root.accent, 0.20)

                Rectangle {
                    id: orb
                    anchors.centerIn: parent
                    width: 104
                    height: 104
                    radius: 52
                    color: Qt.alpha(root.accent, 0.18)
                    border.width: 2
                    border.color: Qt.alpha(root.accent, 0.65)
                    scale: 1 + (root.state === "listening" ? MAssistant.voiceLevelIn
                             : root.state === "speaking" ? MAssistant.voiceLevelOut : 0) * 0.22
                    Behavior on scale { NumberAnimation { duration: 110 } }

                    Text {
                        anchors.centerIn: parent
                        text: root.state === "speaking" ? Icons.get("waveform")
                            : root.state === "thinking" ? Icons.get("brain.head.profile")
                            : root.state === "muted" ? Icons.get("speaker.slash")
                            : Icons.get("waveform")
                        color: root.accent
                        font { family: Theme.iconFont; pixelSize: 34 }
                    }
                }
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                height: 28
                spacing: 3

                Repeater {
                    model: 21
                    Rectangle {
                        required property int index
                        readonly property real level: index < 11 ? MAssistant.voiceLevelIn : MAssistant.voiceLevelOut
                        width: 3
                        radius: 1.5
                        height: 3 + level * 26 * (0.45 + 0.55 * Math.abs(Math.sin(index * 1.7)))
                        anchors.verticalCenter: parent.verticalCenter
                        color: index < 11 ? Theme.accent : Theme.green
                        opacity: 0.75
                    }
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 38
                text: root.statusText
                color: root.state === "muted" ? Theme.textColorDisabled : Theme.textColor
                font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true }
            }
        }

        // ---- controls ----------------------------------------------------
        Row {
            id: controls
            width: parent.width
            height: 54
            spacing: 14

            Item { width: Math.max(0, (parent.width - 48 - 48 - 170 - 56) / 2); height: 1 }

            Rectangle {
                width: 48
                height: 48
                radius: 24
                anchors.verticalCenter: parent.verticalCenter
                color: MAssistant.voiceMuted ? Qt.alpha(Theme.red, 0.20) : Theme.backgroundColorSecondary
                border.width: 1
                border.color: MAssistant.voiceMuted ? Qt.alpha(Theme.red, 0.55) : Theme.border

                Text {
                    anchors.centerIn: parent
                    text: MAssistant.voiceMuted ? Icons.get("waveform.slash") : Icons.get("waveform.badge.microphone")
                    color: MAssistant.voiceMuted ? Theme.red : Theme.textColor
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 2 }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: MAssistant.setMuted(!MAssistant.voiceMuted)
                }
            }

            Rectangle {
                width: 170
                height: 48
                radius: 24
                anchors.verticalCenter: parent.verticalCenter
                color: pttArea.pressed ? Qt.lighter(Theme.accent, 1.2) : Theme.accentBackground
                border.width: 1
                border.color: Qt.alpha(Theme.accent, 0.6)

                Row {
                    anchors.centerIn: parent
                    spacing: 8
                    Text {
                        text: Icons.get("waveform")
                        color: Theme.brighterBlue
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
                    }
                    Text {
                        text: "Hold to talk"
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true }
                    }
                }

                MouseArea {
                    id: pttArea
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    enabled: root.state !== "speaking"
                    onPressed: MAssistant.startPTT(false)
                    onReleased: MAssistant.stopPTT()
                    onCanceled: MAssistant.stopPTT()
                }
            }

            Rectangle {
                width: 48
                height: 48
                radius: 24
                anchors.verticalCenter: parent.verticalCenter
                color: hangArea.containsMouse ? Qt.lighter(Theme.red, 1.15) : Qt.alpha(Theme.red, 0.18)
                border.width: 1
                border.color: Qt.alpha(Theme.red, 0.55)

                Text {
                    anchors.centerIn: parent
                    text: Icons.get("phone.down.fill")
                    color: Theme.textColor
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 2 }
                }
                MouseArea {
                    id: hangArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: MAssistant.setVoice(false)
                }
            }

            Item { width: Math.max(0, (parent.width - 48 - 48 - 170 - 56) / 2); height: 1 }
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: "Speak naturally · Esc ends the call"
            color: Theme.textColorDisabled
            font { family: Theme.font; pixelSize: Theme.fontSize - 7 }
        }
    }
}
