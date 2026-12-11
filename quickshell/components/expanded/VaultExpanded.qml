import QtQuick
import QtQuick.Controls
import qs.utils
import qs.modules
import qs.bar

// Password vault panel. State lives in MVault.
//   Enter            type  username <Tab> password <Enter>   (login)
//   Shift+Enter      type  password only
//   Ctrl+U / Ctrl+T  type  username / one-time code
//   Ctrl+C / Ctrl+O  copy  password / one-time code
//   Ctrl+R           reveal (hidden while screencasting)
//   Ctrl+L           lock
FocusScope {
    id: view

    readonly property var items: MVault.visibleItems
    readonly property var current: MVault.current?.entry ?? null

    function act(mode, enter) {
        if (!current) return
        MVault.typeEntry(current, mode, enter)
        Island.close("vault")
    }

    function submitPassword() {
        const pw = passwordField.text
        passwordField.text = ""
        MVault.unlock(pw)
    }

    anchors.fill: parent

    Component.onCompleted: {
        MVault.open = true
        focusInput()
    }
    Component.onDestruction: MVault.open = false

    function focusInput() {
        if (MVault.locked) passwordField.forceActiveFocus()
        else searchField.forceActiveFocus()
    }

    Connections {
        target: MVault
        function onLockedChanged() { view.focusInput() }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    }

    Column {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 8

        // ---- header --------------------------------------------------------
        Row {
            width: parent.width
            height: 40
            spacing: 10

            Rectangle {
                id: chip
                width: chipRow.implicitWidth + 24
                height: 30
                radius: 15
                anchors.verticalCenter: parent.verticalCenter
                color: MVault.locked ? Theme.darkBlue : Qt.alpha(Theme.green, 0.16)
                border.color: MVault.locked ? Theme.blue : Theme.green
                border.width: 1

                Row {
                    id: chipRow
                    anchors.centerIn: parent
                    spacing: 7
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Icons.get(MVault.locked ? "lock.fill" : "lock.open.fill")
                        color: MVault.locked ? Theme.brighterBlue : Theme.green
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Vault"
                        color: MVault.locked ? Theme.brighterBlue : Theme.green
                        font { family: Theme.font; pixelSize: Theme.fontSize - 4; bold: true }
                    }
                }
            }

            // Master password (locked) / search (unlocked)
            TextField {
                id: passwordField
                visible: MVault.locked && MVault.exists
                width: parent.width - chip.width - parent.spacing
                height: 40
                anchors.verticalCenter: parent.verticalCenter
                echoMode: TextInput.Password
                passwordCharacter: "•"
                enabled: !MVault.busy
                placeholderText: MVault.busy ? "Unlocking…" : "Master password"
                color: Theme.textColor
                placeholderTextColor: Qt.alpha(Theme.textColor, 0.5)
                font { family: Theme.font; pixelSize: Theme.fontSize - 1 }
                leftPadding: 16
                rightPadding: 16
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                onAccepted: view.submitPassword()
                onTextEdited: MVault.errorText = ""
                Keys.onEscapePressed: event => { Island.close("vault"); event.accepted = true }
                background: Rectangle {
                    radius: 12
                    color: passwordField.activeFocus ? Theme.accentBackgroundDark : Theme.backgroundColor
                    border.color: MVault.errorText ? Theme.red
                                : passwordField.activeFocus ? Qt.lighter(Theme.accentBackground, 3) : Theme.backgroundColor
                    border.width: MVault.errorText || passwordField.activeFocus ? 1 : 0
                }
            }

            TextField {
                id: searchField
                visible: !MVault.locked
                width: parent.width - chip.width - lockButton.width - parent.spacing * 2
                height: 40
                anchors.verticalCenter: parent.verticalCenter
                text: MVault.query
                placeholderText: "Search vault…"
                color: Theme.textColor
                placeholderTextColor: Qt.alpha(Theme.textColor, 0.5)
                font { family: Theme.font; pixelSize: Theme.fontSize - 1 }
                leftPadding: 40
                rightPadding: 16
                selectByMouse: true

                onTextEdited: MVault.query = text
                onAccepted: view.act("login", true)
                Keys.onDownPressed: event => { MVault.move(1); event.accepted = true }
                Keys.onUpPressed: event => { MVault.move(-1); event.accepted = true }
                Keys.onEscapePressed: event => { Island.close("vault"); event.accepted = true }
                Keys.onPressed: event => {
                    const ctrl = event.modifiers & Qt.ControlModifier
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                            && (event.modifiers & Qt.ShiftModifier)) {
                        view.act("password", true)
                    } else if (ctrl && event.key === Qt.Key_U) {
                        view.act("username", false)
                    } else if (ctrl && event.key === Qt.Key_T) {
                        view.act("totp", true)
                    } else if (ctrl && event.key === Qt.Key_C && searchField.selectedText === "") {
                        MVault.copyEntry(view.current, "password")
                    } else if (ctrl && event.key === Qt.Key_O) {
                        MVault.copyEntry(view.current, "totp")
                    } else if (ctrl && event.key === Qt.Key_R) {
                        MVault.reveal(view.current)
                    } else if (ctrl && event.key === Qt.Key_L) {
                        MVault.lock()
                    } else {
                        return
                    }
                    event.accepted = true
                }

                background: Rectangle {
                    radius: 12
                    color: searchField.activeFocus ? Theme.accentBackgroundDark : Theme.backgroundColor
                    border.color: searchField.activeFocus ? Qt.lighter(Theme.accentBackground, 3) : Theme.backgroundColor
                    border.width: searchField.activeFocus ? 1 : 0
                }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 13
                    anchors.verticalCenter: parent.verticalCenter
                    text: Icons.get("magnifyingglass")
                    color: Qt.lighter(Theme.backgroundColor, 4)
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 1 }
                }
            }

            Rectangle {
                id: lockButton
                visible: !MVault.locked
                width: 30
                height: 30
                radius: 15
                anchors.verticalCenter: parent.verticalCenter
                color: lockArea.containsMouse ? Theme.backgroundColorSecondary : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: Icons.get("lock.fill")
                    color: lockArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize }
                }
                MouseArea {
                    id: lockArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: MVault.lock()
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.backgroundColor }

        // ---- locked / not set up -------------------------------------------
        Item {
            visible: MVault.locked
            width: parent.width
            height: parent.height - 40 - 1 - 16

            Column {
                anchors.centerIn: parent
                spacing: 8
                width: parent.width - 40

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: !MVault.ready ? "Starting…"
                        : !MVault.exists ? "No vault yet"
                        : MVault.errorText ? MVault.errorText
                        : MVault.notice ? MVault.notice
                        : "Enter your master password"
                    color: MVault.errorText ? Theme.red : Theme.textColorSecondary
                    font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                    wrapMode: Text.Wrap
                }
                Text {
                    visible: MVault.ready && !MVault.exists
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: "Run in a terminal:\n" + MVault.setupCommand
                    color: Theme.textColor
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAnywhere
                    font { family: "monospace"; pixelSize: Theme.fontSize - 4 }
                }
            }
        }

        // ---- unlocked: list ------------------------------------------------
        Item {
            visible: !MVault.locked
            width: parent.width
            height: parent.height - 40 - 1 - 16

            Text {
                anchors.centerIn: parent
                visible: view.items.length === 0
                text: MVault.entries.length === 0 ? "The vault is empty" : "No matches"
                color: Theme.textColorSecondary
                font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
            }

            ListView {
                id: list
                anchors.fill: parent
                anchors.bottomMargin: footer.height + 6
                visible: view.items.length > 0
                clip: true
                spacing: 2
                model: view.items
                currentIndex: MVault.selected
                boundsBehavior: Flickable.StopAtBounds
                onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

                delegate: Item {
                    id: row
                    required property int index
                    required property var modelData
                    readonly property var entry: modelData.entry
                    readonly property bool active: MVault.selected === index
                    readonly property bool isRevealed: MVault.revealed !== null && MVault.revealed.path === entry.path

                    width: list.width
                    height: 46

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 4
                        anchors.rightMargin: 4
                        radius: 8
                        color: row.active ? Theme.accentBackground
                             : rowMouse.containsMouse ? "#14ffffff" : "transparent"
                        border.width: row.active ? 1 : 0
                        border.color: Theme.blue
                        Behavior on color { ColorAnimation { duration: 100 } }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: MVault.selected = row.index
                        onClicked: { MVault.selected = row.index; view.act("login", true) }
                    }

                    Rectangle {
                        id: badge
                        width: 30
                        height: 30
                        radius: 8
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        color: Qt.alpha(Theme.textColor, 0.06)
                        Text {
                            anchors.centerIn: parent
                            text: row.entry.title.charAt(0).toUpperCase()
                            color: Theme.textColor
                            font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }
                        }
                    }

                    Column {
                        anchors.left: badge.right
                        anchors.leftMargin: 10
                        anchors.right: tags.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Text {
                            width: parent.width
                            text: row.entry.title
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.textColor
                            font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true }
                        }
                        Text {
                            width: parent.width
                            text: row.isRevealed ? MVault.revealed.password : row.entry.username
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: row.isRevealed ? Theme.brighterBlue : Theme.textColorSecondary
                            font { family: row.isRevealed ? "monospace" : Theme.font; pixelSize: Theme.fontSize - 5 }
                        }
                    }

                    Row {
                        id: tags
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Text {
                            visible: row.modelData.suggested
                            anchors.verticalCenter: parent.verticalCenter
                            text: "THIS APP"
                            color: Theme.green
                            font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true }
                        }
                        Text {
                            visible: row.entry.group !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.entry.group
                            color: Theme.textColorSecondary
                            font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                        }
                        Text {
                            visible: row.entry.totp
                            anchors.verticalCenter: parent.verticalCenter
                            text: "2FA"
                            color: Theme.textColorSecondary
                            font { family: Theme.font; pixelSize: Theme.fontSize - 6; bold: true }
                        }
                    }
                }
            }

            // Footer: status line or key hints.
            Item {
                id: footer
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 22

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 16
                    elide: Text.ElideRight
                    text: MVault.errorText ? MVault.errorText
                        : MVault.notice ? MVault.notice
                        : MVault.sharing ? "Screencast active · reveal disabled"
                        : "↵ login   ⇧↵ password   ^U user   ^T code   ^C copy   ^R reveal   ^L lock"
                    color: MVault.errorText ? Theme.red : Theme.textColorSecondary
                    font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                }
            }
        }
    }
}
