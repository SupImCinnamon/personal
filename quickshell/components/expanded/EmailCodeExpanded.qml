import QtQuick
import Quickshell
import qs.utils
import qs.modules
import qs.bar
import qs.components.expanded.subcomponents

Item {
    id: view

    readonly property bool hasCode: MEmailCode.hasCode
    readonly property bool error: MEmailCode.state === "error"
    readonly property bool expired: MEmailCode.expired
    readonly property bool timeout: MEmailCode.state === "timeout"
    readonly property bool waiting: MEmailCode.armed && !hasCode && !expired
    readonly property bool sharing: MEmailCode.screencastActive
    readonly property bool notConfigured: !MEmailCode.configured

    anchors.fill: parent

    function statusTitle() {
        if (view.error) {
            if (MEmailCode.errorKind === "auth") return "Couldn't sign in"
            if (MEmailCode.errorKind === "config" || MEmailCode.errorKind === "keyring")
                return "Email watcher isn't set up"
            if (MEmailCode.errorKind === "crashed") return "Watcher stopped"
            return "Email watcher error"
        }
        if (view.expired) return "Code expired"
        if (view.timeout) return "No code found"
        if (view.notConfigured) return "Email watcher isn't set up"
        if (MEmailCode.state === "connecting") return "Connecting…"
        if (MEmailCode.armed) return "Watching your inbox…"
        return "Email code watcher"
    }

    function statusDetail() {
        if (view.error) return MEmailCode.errorText || "Check the setup and try again."
        if (view.expired) return "Request a new code, or watch again."
        if (view.timeout) return "The " + Config.emailWatchMinutes + "-minute watch window ended without a code."
        if (view.notConfigured) return "Run the setup command once; the app password stays in your keyring."
        if (MEmailCode.armed)
            return MEmailCode.accountLabel + (MEmailCode.source !== "" ? " · requested by " + MEmailCode.source : "")
        return "Codes from your inbox appear here automatically."
    }

    function statusIcon() {
        if (view.error) return Icons.get("exclamationmark.triangle.fill")
        if (view.expired || view.timeout) return Icons.get("clock")
        if (view.notConfigured) return Icons.get("envelope.badge.shield.half.filled")
        return Icons.get("envelope.fill")
    }

    function statusColor() {
        if (view.error) return Theme.red
        if (view.expired || view.timeout) return Theme.orange
        if (view.notConfigured) return Theme.orange
        return Theme.brighterBlue
    }

    function closeView() {
        MEmailCode.hideCode()
        if (Island.panel === "emailCode") Island.close("emailCode")
        else Island.expanded = false
    }

    Component.onDestruction: MEmailCode.hideCode()

    // Swallow clicks on empty space; otherwise they reach the island and close it.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    }

    // ---- header ------------------------------------------------------------
    Rectangle {
        id: chip
        x: 16
        y: 14
        width: chipRow.implicitWidth + 24
        height: 30
        radius: 15
        color: Theme.darkBlue
        border.color: Theme.blue
        border.width: 1

        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 7

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Icons.get("envelope.fill")
                color: Theme.brighterBlue
                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: view.hasCode ? "Email code" : view.error ? "Email watcher" : "Watching"
                color: Theme.brighterBlue
                font { family: Theme.font; pixelSize: Theme.fontSize - 4; bold: true }
            }
        }
    }

    Text {
        x: chip.x + chip.width + 10
        y: chip.y
        height: chip.height
        verticalAlignment: Text.AlignVCenter
        width: parent.width - x - 60
        elide: Text.ElideRight
        text: view.hasCode ? MEmailCode.sender
            : MEmailCode.source !== "" ? "via " + MEmailCode.source
            : MEmailCode.accountLabel
        textFormat: Text.PlainText
        color: Theme.textColorSecondary
        font { family: Theme.font; pixelSize: Theme.fontSize - 3 }
    }

    Rectangle {
        id: closeButton
        x: parent.width - 46
        y: 14
        width: 30
        height: 30
        radius: 15
        color: closeArea.containsMouse ? Theme.backgroundColorSecondary : "transparent"

        Text {
            anchors.centerIn: parent
            text: Icons.get("xmark")
            color: closeArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 3 }
        }

        MouseArea {
            id: closeArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: view.closeView()
        }
    }

    // ---- code received -----------------------------------------------------
    Item {
        anchors.fill: parent
        visible: view.hasCode

        CodeCard {
            id: maskedCard
            x: MEmailCode.cardX
            y: MEmailCode.cardY
            width: MEmailCode.cardWidth
            height: MEmailCode.cardHeight
            // The real code is deliberately never passed to the normal island
            // surface; the secure overlay draws it on top only while revealed.
            displayCode: ""
            revealed: false
            label: view.sharing ? "Hidden while screen sharing" : "Click to reveal"
            warning: view.sharing
        }

        MouseArea {
            anchors.fill: maskedCard
            enabled: !view.sharing
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: MEmailCode.toggleReveal()
        }

        Rectangle {
            x: MEmailCode.cardX
            y: MEmailCode.cardY + MEmailCode.cardHeight + 4
            width: MEmailCode.cardWidth
            height: 2
            radius: 1
            color: Theme.backgroundColorTertiary

            Rectangle {
                width: {
                    const span = MEmailCode.expiresAt - MEmailCode.receivedAt
                    if (span <= 0) return 0
                    return parent.width * Math.max(0, Math.min(1, (MEmailCode.expiresAt - MEmailCode.now) / span))
                }
                height: parent.height
                radius: 1
                color: Theme.accent
            }
        }

        Row {
            x: MEmailCode.cardX
            y: 178
            spacing: 10

            EmailActionButton {
                label: MEmailCode.copied && MEmailCode.clipboardSeconds > 0 ? "Copied" : "Copy"
                icon: MEmailCode.copied && MEmailCode.clipboardSeconds > 0
                    ? Icons.get("checkmark") : Icons.get("rectangle.on.rectangle")
                accent: true
                onClicked: MEmailCode.copyCode()
            }

            EmailActionButton {
                label: MEmailCode.revealed ? "Hide" : "Reveal"
                icon: Icons.get(MEmailCode.revealed ? "eye.slash" : "eye")
                enabled: !view.sharing
                onClicked: MEmailCode.toggleReveal()
            }

            EmailActionButton {
                icon: Icons.get("arrow.clockwise")
                onClicked: MEmailCode.checkNow()
            }

            EmailActionButton {
                icon: Icons.get("xmark")
                danger: true
                onClicked: {
                    MEmailCode.dismiss()
                    Island.close("emailCode")
                    Island.expanded = false
                }
            }
        }

        Text {
            x: MEmailCode.cardX
            y: 224
            width: MEmailCode.cardWidth - 65
            elide: Text.ElideRight
            text: MEmailCode.sender
            textFormat: Text.PlainText
            color: Theme.textColor
            font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true }
        }

        Text {
            x: parent.width - MEmailCode.cardX - 60
            y: 224
            width: 60
            horizontalAlignment: Text.AlignRight
            text: MEmailCode.receivedAt > 0 ? Qt.formatTime(new Date(MEmailCode.receivedAt), "HH:mm") : ""
            color: Theme.textColorSecondary
            font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
        }

        Text {
            x: MEmailCode.cardX
            y: 250
            width: MEmailCode.cardWidth
            elide: Text.ElideRight
            text: MEmailCode.copyError !== ""
                ? "Copy failed: " + MEmailCode.copyError
                : view.sharing
                    ? "Screen sharing is active — the code is hidden."
                    : MEmailCode.copied
                        ? (MEmailCode.clipboardSeconds > 0
                            ? "Copied · clipboard clears in " + MEmailCode.clipboardLabel
                            : "Copied · clipboard cleared")
                        : "Expires in " + MEmailCode.expiryLabel
            textFormat: Text.PlainText
            color: MEmailCode.copyError !== "" ? Theme.red
                : view.sharing ? Theme.red
                : MEmailCode.copied ? Theme.green
                : Theme.textColorSecondary
            font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
        }

        Row {
            x: MEmailCode.cardX
            y: 278
            spacing: 7

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Icons.get("lock.shield")
                color: Theme.textColorDisabled
                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 5 }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Secure card · excluded from screen capture"
                color: Theme.textColorDisabled
                font { family: Theme.font; pixelSize: Theme.fontSize - 6 }
            }
        }
    }

    // ---- waiting / idle / error / expired ----------------------------------
    Item {
        anchors.fill: parent
        visible: !view.hasCode

        Column {
            width: 456
            anchors.horizontalCenter: parent.horizontalCenter
            y: 54
            spacing: 8

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: view.statusIcon()
                color: view.statusColor()
                font { family: Theme.iconFont; pixelSize: 38 }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: view.statusTitle()
                textFormat: Text.PlainText
                color: Theme.textColor
                font { family: Theme.font; pixelSize: Theme.fontSize + 2; bold: true }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: view.statusDetail()
                textFormat: Text.PlainText
                color: Theme.textColorSecondary
                font { family: Theme.font; pixelSize: Theme.fontSize - 3 }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: !view.error && !view.notConfigured && MEmailCode.lastStatus !== ""
                text: MEmailCode.lastStatus
                textFormat: Text.PlainText
                color: Theme.orange
                font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
            }

            Rectangle {
                width: parent.width
                height: setupColumn.height + 20
                radius: 10
                color: Theme.backgroundColor
                border.color: Theme.border
                border.width: 1
                visible: view.notConfigured || (view.error && (MEmailCode.errorKind === "config" || MEmailCode.errorKind === "keyring"))

                Column {
                    id: setupColumn
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: 10
                    spacing: 6

                    Text {
                        width: parent.width
                        wrapMode: Text.WrapAnywhere
                        text: MEmailCode.setupCommand
                        textFormat: Text.PlainText
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 6 }
                    }
                    Text {
                        text: "Click the command to copy it. The app password stays in your keyring."
                        color: Theme.textColorDisabled
                        font { family: Theme.font; pixelSize: Theme.fontSize - 7 }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.clipboardText = MEmailCode.setupCommand
                }
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10

                EmailActionButton {
                    visible: view.error || view.expired || view.timeout || !MEmailCode.armed
                    label: view.error ? "Retry" : view.expired || view.timeout ? "Watch again" : "Watch now"
                    icon: Icons.get("arrow.clockwise")
                    accent: true
                    onClicked: {
                        MEmailCode.arm(MEmailCode.source)
                        Island.expanded = true
                    }
                }

                EmailActionButton {
                    visible: MEmailCode.armed && !view.error
                    label: "Check now"
                    icon: Icons.get("arrow.clockwise")
                    onClicked: MEmailCode.checkNow()
                }

                EmailActionButton {
                    visible: MEmailCode.armed && !view.error
                    label: "Stop watching"
                    icon: Icons.get("xmark")
                    danger: true
                    onClicked: {
                        MEmailCode.stopWatching("manual")
                        Island.close("emailCode")
                        Island.expanded = false
                    }
                }

                EmailActionButton {
                    visible: view.error || view.expired || view.timeout
                    label: "Dismiss"
                    icon: Icons.get("xmark")
                    danger: true
                    onClicked: {
                        MEmailCode.dismiss()
                        Island.close("emailCode")
                        Island.expanded = false
                    }
                }
            }
        }
    }
}
