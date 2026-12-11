import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Pipewire
import qs.utils
import qs.bar
import qs.components.bridges
import qs.components.expanded.subcomponents
import qs.modules

Rectangle {
    id: cc
    readonly property real volume: Pipewire.defaultAudioSink?.audio?.volume ?? 0

    // Keeps the sink's audio properties live while the panel is open.
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    anchors.fill: parent
    color: "transparent"

    // Defer the slow hardware/CLI probes until the opening animation is done.
    Component.onCompleted: {
        MControlCenter.reset()
        refreshTimer.start()
    }

    Component.onDestruction: {
        MControlCenter.reset()
        MNetwork.cancelPassword()
        MNetwork.setScanning(false)
        MBluetooth.setScanning(false)
    }

    Connections {
        target: MControlCenter
        function onPageChanged() {
            if (MControlCenter.page !== "wifi") MNetwork.cancelPassword()
            MNetwork.setScanning(MControlCenter.page === "wifi")
            MBluetooth.setScanning(MControlCenter.page === "bluetooth")
        }
    }

    Timer {
        id: refreshTimer
        interval: 450
        onTriggered: {
            MSystem.refreshBrightness()
            MVpn.refresh()
            MNetwork.refreshWiredIp()
            MWeather.refresh()
        }
    }

    function pickAvatar() {
        MFileChooser.pickFile(urls => MUser.setAvatar(urls[0]))
        Island.open("portal")
    }

    // Fixed size: the pill's opening spring resizes the window, but the layout
    // must not reflow with it, or every card shifts while it animates.
    ColumnLayout {
        width: 935
        height: 730
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 15
        spacing: 15

        // ---- top bar ------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 55
            radius: 16
            color: Theme.backgroundColor

            Item {
                anchors.fill: parent

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12

                    Item {
                        id: avatar
                        width: 45
                        height: 45

                        ClippingRectangle {
                            anchors.fill: parent
                            radius: 25

                            Image {
                                id: avatarImage
                                property bool failed: false
                                anchors.fill: parent
                                source: failed ? MUser.fallback : MUser.avatar
                                fillMode: Image.PreserveAspectCrop
                                sourceSize: Qt.size(90, 90)
                                smooth: true
                                mipmap: true
                                asynchronous: true
                                onStatusChanged: if (status === Image.Error) failed = true

                                Connections {
                                    target: MUser
                                    function onAvatarChanged() { avatarImage.failed = false }
                                }
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 25
                            color: "transparent"
                            border.width: 2
                            border.color: avatarArea.containsMouse ? Theme.blue : "transparent"
                            Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
                        }

                        MouseArea {
                            id: avatarArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: cc.pickAvatar()
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 0
                        Text {
                            text: "Cinnamon"
                            color: Theme.textColor
                            font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }
                        }
                        Text {
                            text: "EndeavourOS"
                            color: Theme.textColorSecondary
                            font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }
                        }
                    }
                }

                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatTime(Time.date, "hh:mm")
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSizeBig; bold: true }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatDate(Time.date, "ddd, d MMM")
                        color: Theme.textColorSecondary
                        font { family: Theme.font; pixelSize: Theme.fontSize - 4; bold: true }
                    }
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 7
                    anchors.verticalCenter: parent.verticalCenter
                    width: 96
                    height: 40
                    radius: 20
                    color: Qt.lighter(Theme.backgroundColor, 1.6)

                    Row {
                        anchors.centerIn: parent
                        spacing: 4
                        TopButton { icon: Icons.symbols["gearshape"] }
                        TopButton { icon: Icons.symbols["ellipsis"] }
                    }
                }
            }
        }

        // ---- main area ----------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 15

            ColumnLayout {
                Layout.preferredWidth: 580
                Layout.minimumWidth: 580
                Layout.maximumWidth: 580
                Layout.fillWidth: false
                Layout.fillHeight: true
                spacing: 15

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 340
                    spacing: 15

                    ColumnLayout {
                        Layout.preferredWidth: 350
                        Layout.minimumWidth: 350
                        Layout.maximumWidth: 350
                        Layout.fillWidth: false
                        Layout.preferredHeight: 340
                        spacing: 15

                        NetworkCard {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 250
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 75
                            spacing: 16

                            ActionTile {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                icon: "eyedropper.full"
                            }
                            ActionTile {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                icon: "record.circle"
                            }
                            ActionTile {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                icon: "moon.stars.fill"
                                active: MSystem.nightLight
                                activeTint: Theme.orange
                                onClicked: MSystem.toggleNightLight()
                            }
                            ActionTile {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                icon: "shazam.logo.fill"
                                onClicked: {
                                    Island.close("controlCenter")
                                    SongrecBridge.toggle()
                                }
                            }
                        }
                    }

                    SliderCard {
                        Layout.preferredWidth: 100
                        Layout.minimumWidth: 100
                        Layout.maximumWidth: 100
                        Layout.preferredHeight: 340
                        icon: Icons.symbols["sun.max.fill"]
                        value: MSystem.brightness
                        onSeek: v => MSystem.brightness = v
                    }

                    SliderCard {
                        Layout.preferredWidth: 100
                        Layout.minimumWidth: 100
                        Layout.maximumWidth: 100
                        Layout.preferredHeight: 340
                        icon: Util.volumeIcon(cc.volume)
                        value: cc.volume
                        onSeek: v => {
                            const sink = Pipewire.defaultAudioSink
                            if (sink?.audio) sink.audio.volume = v
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 210
                    spacing: 15

                    CalendarCard {
                        Layout.preferredWidth: 350
                        Layout.minimumWidth: 350
                        Layout.maximumWidth: 350
                        Layout.fillHeight: true
                    }

                    WeatherCard {
                        Layout.preferredWidth: 215
                        Layout.minimumWidth: 215
                        Layout.maximumWidth: 215
                        Layout.fillHeight: true
                    }
                }

                PowerBar {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 78
                }
            }

            NotificationsCard {
                Layout.fillWidth: true
                Layout.preferredWidth: 340
                Layout.minimumWidth: 340
                Layout.maximumWidth: 340
                Layout.fillHeight: true
            }
        }
    }

    // ---- reusable pieces --------------------------------------------------

    component TopButton: Rectangle {
        id: btn
        property string icon

        width: 34
        height: 34
        radius: 17
        color: area.containsMouse ? Qt.lighter(Theme.backgroundColor, 2.2) : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        Text {
            anchors.centerIn: parent
            text: btn.icon
            color: Theme.textColor
            font { family: Theme.iconFont; pixelSize: Theme.fontSize + 2 }
        }

        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
        }
    }

    component ActionTile: Rectangle {
        id: tile
        property string icon
        property bool active: false
        property color activeTint: Theme.accent
        signal clicked()

        radius: 16
        color: tile.active ? Qt.alpha(tile.activeTint, 0.16)
             : tileArea.containsMouse ? Theme.backgroundColorSecondary
             : Theme.backgroundColor
        border.width: tile.active ? 1 : 0
        border.color: tile.active ? tile.activeTint : "transparent"
        scale: tileArea.pressed ? 0.96 : tileArea.containsMouse ? 1.04 : 1
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

        Text {
            anchors.centerIn: parent
            text: Icons.get(tile.icon)
            color: tile.active ? tile.activeTint : Theme.textColor
            font { family: Theme.iconFont; pixelSize: Theme.fontSize + 12 }
        }

        MouseArea {
            id: tileArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.clicked()
        }
    }

    component SliderCard: Rectangle {
        id: card
        property string icon
        property real value: 0
        signal seek(real v)

        radius: 16
        color: Theme.backgroundColor

        Column {
            anchors.centerIn: parent
            spacing: 12

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: card.icon
                color: Theme.textColor
                font { family: Theme.iconFont; pixelSize: Theme.fontSize + 10 }
            }

            ClippingRectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 60
                height: 210
                radius: 24
                color: Qt.darker(Theme.backgroundColor, 1.3)

                Rectangle {
                    width: parent.width
                    height: parent.height * Math.max(0, Math.min(1, card.value))
                    anchors.bottom: parent.bottom
                    bottomLeftRadius: 16
                    bottomRightRadius: 16
                    color: Theme.textColor
                    Behavior on height { NumberAnimation { duration: 80; easing.type: Easing.OutQuad } }
                }

                MouseArea {
                    anchors.fill: parent

                    function seekAt(y) {
                        card.seek(Math.max(0, Math.min(1, 1 - y / height)))
                    }
                    onPressed: mouse => seekAt(mouse.y)
                    onPositionChanged: mouse => { if (pressed) seekAt(mouse.y) }
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Math.round(card.value * 100) + "%"
                color: Theme.textColor
                font { family: Theme.font; pixelSize: Theme.fontSize }
                renderType: Text.NativeRendering
            }
        }
    }

    component Toggle: Rectangle {
        id: sw
        property bool checked: false
        property bool busy: false

        width: 36
        height: 20
        radius: 10
        color: sw.checked ? Theme.accent : Theme.backgroundColorTertiary
        border.width: 1
        border.color: sw.checked ? Theme.blue : Theme.border
        opacity: sw.busy ? 0.55 : 1
        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        Rectangle {
            width: 14
            height: 14
            radius: 7
            y: 3
            x: sw.checked ? parent.width - width - 3 : 3
            color: Theme.textColor
            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }
    }

    component ConnectionRow: Item {
        id: row
        property string icon
        property string title
        property string detail
        property bool active: false
        property bool available: true
        property bool busy: false
        signal toggled()
        signal activated()

        implicitHeight: 52

        Rectangle {
            anchors.fill: parent
            radius: 10
            color: row.available && (rowMouse.containsMouse || toggleMouse.containsMouse)
                ? "#14ffffff" : "transparent"
            Behavior on color { ColorAnimation { duration: 100 } }
        }

        Text {
            id: rowIcon
            width: 26
            anchors.left: parent.left
            anchors.leftMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignHCenter
            text: Icons.get(row.icon)
            color: row.active ? Theme.brighterBlue : Theme.textColorSecondary
            opacity: row.available ? 1 : 0.4
            font { family: Theme.iconFont; pixelSize: Theme.fontSize }
        }

        Column {
            anchors.left: rowIcon.right
            anchors.leftMargin: 8
            anchors.right: control.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: -1

            Text {
                width: parent.width
                text: row.title
                elide: Text.ElideRight
                color: row.available ? Theme.textColor : Theme.textColorDisabled
                font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }
            }
            Text {
                width: parent.width
                text: row.detail
                elide: Text.ElideRight
                color: Qt.lighter(Theme.backgroundColor, 4)
                font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
            }
        }

        Item {
            id: control
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            width: 36
            height: 20

            Toggle {
                anchors.fill: parent
                checked: row.active
                busy: row.busy
            }
        }

        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: row.available
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: row.activated()
        }

        // The switch takes its own click; the rest of the row opens the submenu.
        MouseArea {
            id: toggleMouse
            anchors.fill: control
            hoverEnabled: true
            enabled: row.available
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: row.toggled()
        }
    }

    component NetworkCard: Rectangle {
        id: card
        radius: 16
        color: Theme.backgroundColor

        readonly property string page: MControlCenter.page
        readonly property var pending: MNetwork.pendingNetwork
        readonly property string pageTitle: ({
            wifi: "Wi-Fi",
            ethernet: "Ethernet",
            bluetooth: "Bluetooth",
            vpn: "ProtonVPN"
        })[page] ?? ""

        readonly property string pageStatus: {
            switch (page) {
            case "wifi":
                if (card.pending) return MNetwork.securityLabel(card.pending)
                return !MNetwork.wifiEnabled ? "Off"
                     : MNetwork.wifiDevice?.scannerEnabled ? "Scanning…"
                     : MNetwork.wifiList.length + " networks"
            case "bluetooth":
                return !MBluetooth.enabled ? "Off"
                     : MBluetooth.adapter?.discovering ? "Searching…"
                     : MBluetooth.deviceList.length + " devices"
            case "vpn":
                return MVpn.detail
            case "ethernet":
                return MNetwork.wiredConnected ? "Connected" : "Not connected"
            default:
                return ""
            }
        }

        readonly property var items: {
            switch (page) {
            case "wifi":
                return MNetwork.wifiList.map(n => ({
                    kind: "wifi",
                    payload: n,
                    icon: "wifi",
                    title: n.name || "Hidden network",
                    detail: MNetwork.wifiStatus(n),
                    trailing: n.signalStrength > 0 ? Math.round(n.signalStrength * 100) + "%" : "",
                    active: n.connected,
                    enabled: n.connected || MNetwork.canConnectWifi(n) || MNetwork.needsPassword(n)
                }))
            case "bluetooth":
                return MBluetooth.deviceList.map(d => ({
                    kind: "bt",
                    payload: d,
                    icon: MBluetooth.deviceIcon(d),
                    title: d.name || d.deviceName || d.address,
                    detail: MBluetooth.deviceStatus(d),
                    trailing: d.connected && d.batteryAvailable
                        ? Math.round(d.battery * 100) + "%" : "",
                    active: d.connected,
                    enabled: true
                }))
            case "vpn":
                return MVpn.freeCountries.map(c => ({
                    kind: "vpn",
                    payload: c.code,
                    icon: c.code ? "globe" : "bolt.horizontal.fill",
                    title: c.name,
                    detail: c.code || "Automatic",
                    trailing: "",
                    active: false,
                    enabled: !MVpn.busy
                }))
            case "ethernet":
                return MNetwork.wiredInfo.map(i => ({
                    kind: "info",
                    icon: i.icon,
                    title: i.label,
                    detail: i.value,
                    trailing: "",
                    active: false,
                    enabled: false
                }))
            default:
                return []
            }
        }

        function activate(item) {
            switch (item.kind) {
            case "wifi": MNetwork.activateNetwork(item.payload); break
            case "bt": MBluetooth.toggleDevice(item.payload); break
            case "vpn": MVpn.connectCountry(item.payload); break
            }
        }

        function connectPsk() {
            if (!MNetwork.pendingNetwork || MNetwork.pendingPassword.length === 0) return
            MNetwork.connectWithPassword(MNetwork.pendingPassword)
        }

        function goBack() {
            if (MNetwork.pendingNetwork) {
                MNetwork.cancelPassword()
                return
            }
            MControlCenter.back()
        }

        // ---- connections list ---------------------------------------------
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 4
            visible: card.page === ""

            ConnectionRow {
                Layout.fillWidth: true
                icon: MNetwork.wifiEnabled ? "wifi" : "wifi.slash"
                title: "Wi-Fi"
                detail: MNetwork.wifiDetail
                active: MNetwork.wifiEnabled
                available: MNetwork.wifiDevice !== null
                onToggled: MNetwork.toggleWifi()
                onActivated: MControlCenter.open("wifi")
            }

            ConnectionRow {
                Layout.fillWidth: true
                icon: "network"
                title: "Ethernet"
                detail: MNetwork.wiredDetail
                active: MNetwork.wiredConnected
                available: MNetwork.wiredDevice !== null
                onToggled: MNetwork.toggleWired()
                onActivated: MControlCenter.open("ethernet")
            }

            ConnectionRow {
                Layout.fillWidth: true
                icon: "dot.radiowaves.left.and.right"
                title: "Bluetooth"
                detail: MBluetooth.detail
                active: MBluetooth.enabled
                available: MBluetooth.available
                onToggled: MBluetooth.toggle()
                onActivated: MControlCenter.open("bluetooth")
            }

            ConnectionRow {
                Layout.fillWidth: true
                icon: "lock.shield.fill"
                title: "ProtonVPN"
                detail: MVpn.detail
                active: MVpn.connected
                busy: MVpn.busy
                available: MVpn.status !== "error"
                onToggled: MVpn.toggle()
                onActivated: MControlCenter.open("vpn")
            }
        }

        // ---- sub-page ------------------------------------------------------
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 6
            visible: card.page !== ""

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 30

                Row {
                    id: backRow
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Rectangle {
                        width: 26
                        height: 26
                        radius: 13
                        color: backArea.containsMouse ? Qt.lighter(Theme.backgroundColor, 1.6) : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        Text {
                            anchors.centerIn: parent
                            text: Icons.get("chevron.left")
                            color: backArea.containsMouse ? Theme.brighterBlue : Theme.textColor
                            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 3 }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: card.pageTitle
                        color: backArea.containsMouse ? Theme.brighterBlue : Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }
                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                    }
                }

                MouseArea {
                    id: backArea
                    anchors.fill: backRow
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.goBack()
                }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: card.pageStatus
                    color: Qt.lighter(Theme.backgroundColor, 4)
                    font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !(card.page === "wifi" && card.pending !== null)

                ListView {
                    id: subList
                    anchors.fill: parent
                    clip: true
                    spacing: 2
                    model: card.items
                    boundsBehavior: Flickable.StopAtBounds
                    visible: card.items.length > 0

                    delegate: Rectangle {
                        id: subRow
                        required property var modelData
                        readonly property bool hovered: subArea.containsMouse && modelData.enabled !== false

                        width: subList.width
                        height: 44
                        radius: 10
                        color: modelData.active ? Theme.accentBackground
                             : hovered ? "#14ffffff" : "transparent"
                        border.width: modelData.active ? 1 : 0
                        border.color: Theme.blue
                        opacity: modelData.kind === "info" || modelData.enabled !== false ? 1 : 0.45

                        Text {
                            id: subIcon
                            width: 24
                            anchors.left: parent.left
                            anchors.leftMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            text: Icons.get(subRow.modelData.icon)
                            color: subRow.modelData.active ? Theme.brighterBlue : Theme.textColorSecondary
                            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 2 }
                        }

                        Column {
                            anchors.left: subIcon.right
                            anchors.leftMargin: 8
                            anchors.right: subRight.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: -1

                            Text {
                                width: parent.width
                                text: subRow.modelData.title
                                elide: Text.ElideRight
                                color: Theme.textColor
                                font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true }
                            }
                            Text {
                                width: parent.width
                                text: subRow.modelData.detail
                                elide: Text.ElideRight
                                color: Qt.lighter(Theme.backgroundColor, 4)
                                font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                            }
                        }

                        Text {
                            id: subRight
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: subRow.modelData.trailing
                            color: subRow.modelData.active ? Theme.brighterBlue : Theme.textColorSecondary
                            font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                        }

                        MouseArea {
                            id: subArea
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: subRow.modelData.enabled !== false
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: card.activate(subRow.modelData)
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: card.items.length === 0
                    text: {
                        switch (card.page) {
                        case "wifi": return MNetwork.wifiEnabled ? "No networks found" : "Wi-Fi is off"
                        case "bluetooth": return MBluetooth.enabled ? "No devices found" : "Bluetooth is off"
                        case "vpn": return MVpn.busy ? "Connecting…" : "No servers"
                        default: return ""
                        }
                    }
                    color: Qt.lighter(Theme.backgroundColor, 4)
                    font { family: Theme.font; pixelSize: Theme.fontSize - 3 }
                }
            }

            // ---- Wi-Fi password prompt ------------------------------------
            ColumnLayout {
                id: pskForm
                visible: card.page === "wifi" && card.pending !== null
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 8
                onVisibleChanged: if (visible) {
                    pskField.text = ""
                    Qt.callLater(pskField.forceActiveFocus)
                }

                Text {
                    Layout.fillWidth: true
                    text: card.pending?.name ?? ""
                    elide: Text.ElideRight
                    color: Theme.textColor
                    font { family: Theme.font; pixelSize: Theme.fontSize; bold: true }
                }

                Text {
                    Layout.fillWidth: true
                    text: MNetwork.securityLabel(card.pending)
                    color: Qt.lighter(Theme.backgroundColor, 4)
                    font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                }

                TextField {
                    id: pskField
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    text: MNetwork.pendingPassword
                    placeholderText: "Wi-Fi password"
                    echoMode: TextInput.Password
                    color: Theme.textColor
                    placeholderTextColor: Qt.alpha(Theme.textColor, 0.5)
                    font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                    leftPadding: 12
                    selectByMouse: true
                    onTextEdited: MNetwork.pendingPassword = text
                    onAccepted: card.connectPsk()
                    Keys.onEscapePressed: MNetwork.cancelPassword()

                    background: Rectangle {
                        radius: 10
                        color: pskField.activeFocus ? Theme.accentBackgroundDark : Theme.backgroundColorSecondary
                        border.color: pskField.activeFocus ? Qt.lighter(Theme.accentBackground, 3) : Theme.border
                        border.width: 1
                    }
                }

                Item { Layout.fillHeight: true }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Item { Layout.fillWidth: true }

                    PillButton {
                        label: "Cancel"
                        onClicked: MNetwork.cancelPassword()
                    }
                    PillButton {
                        label: "Connect"
                        primary: true
                        active: MNetwork.pendingPassword.length > 0
                        onClicked: card.connectPsk()
                    }
                }
            }
        }
    }

    component PowerBar: Rectangle {
        radius: 16
        color: Theme.backgroundColor

        RowLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 10

            PowerButton {
                Layout.fillWidth: true
                Layout.fillHeight: true
                icon: "moon.zzz.fill"
                label: "Sleep"
                onClicked: MSystem.suspend()
            }
            PowerButton {
                Layout.fillWidth: true
                Layout.fillHeight: true
                icon: "arrow.clockwise"
                label: "Restart"
                onClicked: MSystem.reboot()
            }
            PowerButton {
                Layout.fillWidth: true
                Layout.fillHeight: true
                icon: "rectangle.portrait.and.arrow.right"
                label: "Log out"
                onClicked: MSystem.logout()
            }
            PowerButton {
                Layout.fillWidth: true
                Layout.fillHeight: true
                icon: "power"
                label: "Power off"
                danger: true
                onClicked: MSystem.powerOff()
            }
        }
    }

    component PowerButton: Rectangle {
        id: btn
        property string icon
        property string label
        property bool danger: false
        signal clicked()

        radius: 12
        color: area.containsMouse
            ? (btn.danger ? Qt.alpha(Theme.red, 0.18) : Qt.alpha(Theme.textColor, 0.07))
            : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        Row {
            anchors.centerIn: parent
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Icons.get(btn.icon)
                color: btn.danger && area.containsMouse ? Theme.red : Theme.textColor
                font { family: Theme.iconFont; pixelSize: Theme.fontSize + 3 }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: btn.label
                color: btn.danger && area.containsMouse ? Theme.red : Theme.textColor
                font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true }
            }
        }

        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    component NotificationsCard: Rectangle {
        radius: 16
        color: Theme.backgroundColor

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 15
            spacing: 12

            RowLayout {
                Layout.fillWidth: true

                Text {
                    text: "Notifications"
                    color: Theme.textColor
                    font { family: Theme.font; pixelSize: Theme.fontSize; bold: true }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 18
                    color: muteArea.containsMouse ? Qt.lighter(Theme.backgroundColor, 2.1)
                         : Qt.lighter(Theme.backgroundColor, 1.6)

                    Text {
                        anchors.centerIn: parent
                        text: MNotifications.muted ? Icons.symbols["bell.slash.fill"] : Icons.symbols["bell.fill"]
                        color: MNotifications.muted ? Theme.orange : Theme.textColor
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize + 2 }
                        Behavior on color { ColorAnimation { duration: 200 } }
                    }

                    MouseArea {
                        id: muteArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: MNotifications.muted = !MNotifications.muted
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: list
                    anchors.fill: parent
                    visible: MNotifications.history.count > 0
                    clip: true
                    spacing: 10
                    model: MNotifications.history
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        id: notifRow
                        required property int index
                        required property var notif
                        required property string appName
                        required property string summary
                        required property string body
                        required property var time

                        width: list.width
                        height: content.height + 20
                        radius: 12
                        color: Qt.lighter(Theme.backgroundColor, 1.6)

                        Row {
                            id: content
                            width: parent.width - 24
                            anchors.centerIn: parent
                            spacing: 10

                            Image {
                                id: notifIcon
                                width: 34
                                height: 34
                                anchors.verticalCenter: parent.verticalCenter
                                source: Util.notificationIcon(notif)
                                fillMode: Image.PreserveAspectFit
                                sourceSize: Qt.size(68, 68)
                                asynchronous: false
                                cache: false
                            }

                            Column {
                                width: parent.width - notifIcon.width - parent.spacing
                                spacing: 2

                                Row {
                                    width: parent.width
                                    spacing: 8

                                    Text {
                                        width: parent.width - notifTime.implicitWidth - parent.spacing
                                        text: Util.capitalize(appName)
                                        color: Theme.textColor
                                        elide: Text.ElideRight
                                        font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true }
                                    }

                                    Text {
                                        id: notifTime
                                        text: MNotifications.timeLabel(notifRow.time)
                                        color: Qt.lighter(Theme.backgroundColor, 4)
                                        font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                                    }
                                }
                                Text {
                                    width: parent.width
                                    text: summary
                                    color: Theme.textColorSecondary
                                    elide: Text.ElideRight
                                    font { family: Theme.font; pixelSize: Theme.fontSize - 3 }
                                }
                                Text {
                                    width: parent.width
                                    visible: text !== ""
                                    text: body
                                    color: Theme.textColor
                                    opacity: 0.85
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: MNotifications.dismiss(notifRow.index)
                        }
                    }
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 10
                    visible: MNotifications.history.count === 0

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Icons.symbols["bell.badge.fill"]
                        color: Qt.lighter(Theme.backgroundColor, 4)
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize + 28 }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "All quiet for now."
                        color: Qt.lighter(Theme.backgroundColor, 4)
                        font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                radius: 12
                visible: MNotifications.history.count > 0
                color: clearArea.containsMouse ? Qt.lighter(Theme.backgroundColor, 2.1)
                     : Qt.lighter(Theme.backgroundColor, 1.6)

                Text {
                    anchors.centerIn: parent
                    text: "Clear all"
                    color: Theme.textColor
                    font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }
                }

                MouseArea {
                    id: clearArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: MNotifications.clearAll()
                }
            }
        }
    }

    component NavButton: Rectangle {
        id: nb
        property string icon
        signal clicked()

        width: 22
        height: 22
        radius: 11
        color: nbArea.containsMouse ? Qt.lighter(Theme.backgroundColor, 1.6) : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        Text {
            anchors.centerIn: parent
            text: Icons.get(nb.icon)
            color: nbArea.containsMouse ? Theme.brighterBlue : Theme.textColor
            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 6 }
        }

        MouseArea {
            id: nbArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: nb.clicked()
        }
    }

    component CalendarCard: Rectangle {
        id: cal
        property int monthOffset: 0
        property date today: new Date()

        radius: 16
        color: Theme.backgroundColor

        // Swallow clicks so they don't fall through to the island and close it.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        }

        readonly property date shown: {
            const d = new Date(cal.today)
            d.setDate(1)
            d.setMonth(d.getMonth() + cal.monthOffset)
            return d
        }

        readonly property var cells: {
            const y = cal.shown.getFullYear()
            const m = cal.shown.getMonth()
            const first = new Date(y, m, 1)
            const lead = (first.getDay() + 6) % 7   // Monday = 0
            const start = new Date(y, m, 1 - lead)
            const out = []
            for (let i = 0; i < 42; i++) {
                const d = new Date(start)
                d.setDate(start.getDate() + i)
                out.push({
                    day: d.getDate(),
                    inMonth: d.getMonth() === m,
                    today: d.getDate() === cal.today.getDate()
                        && d.getMonth() === cal.today.getMonth()
                        && d.getFullYear() === cal.today.getFullYear()
                })
            }
            return out
        }

        Timer {
            interval: 60000
            repeat: true
            running: true
            onTriggered: {
                const d = new Date()
                if (d.getDate() !== cal.today.getDate()
                        || d.getMonth() !== cal.today.getMonth()
                        || d.getFullYear() !== cal.today.getFullYear())
                    cal.today = d
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 24

                Text {
                    text: Qt.formatDate(cal.shown, "MMMM yyyy")
                    color: Theme.textColor
                    font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: cal.monthOffset = 0
                    }
                }

                Item { Layout.fillWidth: true }

                NavButton {
                    icon: "chevron.left"
                    onClicked: cal.monthOffset--
                }
                NavButton {
                    icon: "chevron.right"
                    onClicked: cal.monthOffset++
                }
            }

            Row {
                Layout.fillWidth: true
                Layout.preferredHeight: 16

                Repeater {
                    model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                    delegate: Item {
                        required property string modelData
                        width: parent.width / 7
                        height: 16

                        Text {
                            anchors.centerIn: parent
                            text: modelData
                            color: Qt.lighter(Theme.backgroundColor, 4)
                            font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                        }
                    }
                }
            }

            Grid {
                id: grid
                Layout.fillWidth: true
                Layout.preferredHeight: 132
                columns: 7
                rowSpacing: 0
                columnSpacing: 0

                Repeater {
                    model: cal.cells
                    delegate: Item {
                        required property var modelData
                        width: grid.width / 7
                        height: 22

                        Rectangle {
                            anchors.centerIn: parent
                            width: 20
                            height: 20
                            radius: 10
                            color: modelData.today ? Theme.accentBackground : "transparent"
                            border.width: modelData.today ? 1 : 0
                            border.color: Theme.blue
                        }

                        Text {
                            anchors.centerIn: parent
                            text: modelData.day
                            color: modelData.today ? Theme.brighterBlue
                                 : modelData.inMonth ? Theme.textColor : Theme.textColorDisabled
                            opacity: modelData.inMonth ? 1 : 0.5
                            font {
                                family: Theme.font
                                pixelSize: Theme.fontSize - 4
                                bold: modelData.today
                            }
                        }
                    }
                }
            }
        }
    }

    component WeatherCard: Rectangle {
        radius: 16
        color: Theme.backgroundColor

        // Swallow clicks so they don't fall through to the island and close it.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: MWeather.place
                elide: Text.ElideRight
                color: Qt.lighter(Theme.backgroundColor, 4)
                font { family: Theme.font; pixelSize: Theme.fontSize - 5; bold: true }
            }

            RowLayout {
                Layout.fillWidth: true

                Text {
                    text: MWeather.tempText
                    color: Theme.textColor
                    font { family: Theme.font; pixelSize: Theme.fontSizeBig + 8; bold: true }
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: Icons.get(MWeather.currentIcon)
                    color: Theme.brighterBlue
                    font { family: Theme.iconFont; pixelSize: Theme.fontSizeBig + 2 }
                }
            }

            Text {
                Layout.fillWidth: true
                text: MWeather.condition
                elide: Text.ElideRight
                color: Theme.textColor
                font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true }
            }

            Text {
                Layout.fillWidth: true
                text: MWeather.rangeText
                color: Qt.lighter(Theme.backgroundColor, 4)
                font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
            }

            Item { Layout.fillHeight: true }

            Row {
                Layout.fillWidth: true
                Layout.preferredHeight: 58

                Repeater {
                    model: MWeather.forecast
                    delegate: Item {
                        required property var modelData
                        width: parent.width / 3
                        height: 58

                        Column {
                            anchors.centerIn: parent
                            spacing: 1

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.label
                                color: Qt.lighter(Theme.backgroundColor, 4)
                                font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Icons.get(MWeather.iconFor(modelData.code))
                                color: Theme.brighterBlue
                                font { family: Theme.iconFont; pixelSize: Theme.fontSize + 2 }
                            }
                            // Number centered under the icon; the degree hangs to the right so
                            // it doesn't pull "12" off-centre compared to "9".
                            Item {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: tempText.implicitWidth
                                height: tempText.implicitHeight

                                Text {
                                    id: tempText
                                    anchors.centerIn: parent
                                    text: Math.round(modelData.max)
                                    color: Theme.textColor
                                    font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: true }
                                }
                                Text {
                                    anchors.left: tempText.right
                                    anchors.top: tempText.top
                                    anchors.topMargin: -2
                                    text: "°"
                                    color: Theme.textColor
                                    font { family: Theme.font; pixelSize: Theme.fontSize - 7; bold: true }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

}
