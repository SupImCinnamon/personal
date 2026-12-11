import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Qt.labs.folderlistmodel
import Quickshell
import qs.utils
import qs.modules

// A minimal file browser living inside the island.
// All state lives in MFileChooser so both screens stay in sync; this only renders.
FocusScope {
    id: picker
    signal accepted(var uris)
    signal cancelled()

    readonly property bool isSave: MFileChooser.isSave
    readonly property string home: MFileChooser.home

    // A click that lands right after opening a folder is the second half of a
    // double click on that folder; it shouldn't pick a file in the new one.
    property double openedAt: 0

    readonly property bool canConfirm: isSave ? MFileChooser.fileName.trim() !== ""
        : MFileChooser.dirMode ? true
        : MFileChooser.picked.length > 0

    function confirm() {
        if (isSave) {
            const name = MFileChooser.fileName.trim()
            if (!name || name.includes("/")) return
            if (existsHere(name) && !MFileChooser.askOverwrite) {
                MFileChooser.askOverwrite = true
                return
            }
            accepted([MFileChooser.toUrl(MFileChooser.folderPath.replace(/\/$/, "") + "/" + name)])
        } else if (MFileChooser.dirMode) {
            accepted(MFileChooser.picked.length ? MFileChooser.picked : [MFileChooser.folder])
        } else if (MFileChooser.picked.length) {
            accepted(MFileChooser.picked)
        }
    }

    // Click (or double click) on a row, from any list.
    function activate(path, isDir, name, double) {
        if (!MFileChooser.accepts(name, isDir)) return
        if (isDir) {
            if (Date.now() - openedAt < 400) return
            openedAt = Date.now()
            MFileChooser.open(path)
            return
        }
        if (!double && Date.now() - openedAt < 400) return

        const url = MFileChooser.toUrl(path)
        if (isSave) {
            const dir = MFileChooser.dirname(path)
            if (dir !== MFileChooser.folderPath) MFileChooser.navigate(dir)
            MFileChooser.query = ""
            MFileChooser.fileName = name
            MFileChooser.askOverwrite = false
            if (double) confirm()
        } else if (MFileChooser.multiple) {
            if (!double) MFileChooser.togglePick(url)
            else {
                if (!MFileChooser.picked.includes(url)) MFileChooser.picked = MFileChooser.picked.concat([url])
                confirm()
            }
        } else {
            MFileChooser.picked = [url]
            if (double) confirm()
        }
    }

    function existsHere(name) {
        for (let i = 0; i < dir.count; i++)
            if (dir.get(i, "fileName") === name) return true
        return false
    }

    // Path mode: which names in the folder start with what was typed.
    function matchesPrefix(name) {
        return !MFileChooser.pathMode || name.toLowerCase().startsWith(MFileChooser.pathPrefix.toLowerCase())
    }

    readonly property var pathMatches: {
        dir.status; dir.count; MFileChooser.pathPrefix   // dependencies
        const out = []
        for (let i = 0; i < dir.count; i++) {
            const name = dir.get(i, "fileName")
            if (matchesPrefix(name)) out.push({ name: name, path: dir.get(i, "filePath"), isDir: dir.get(i, "fileIsDir") })
        }
        return out
    }

    // Tab in path mode: complete as far as the matches agree.
    function complete() {
        const m = pathMatches
        if (!MFileChooser.pathMode || m.length === 0) return
        let common = m[0].name
        for (const e of m) {
            let i = 0
            while (i < common.length && i < e.name.length && common[i].toLowerCase() === e.name[i].toLowerCase()) i++
            common = common.slice(0, i)
        }
        const base = MFileChooser.query.replace(/[^\/]*$/, "")
        MFileChooser.query = base + (m.length === 1 ? m[0].name + (m[0].isDir ? "/" : "") : common)
    }

    // Enter in the search box.
    function enter() {
        if (MFileChooser.searchMode) {
            const r = MFileChooser.results.find(x => MFileChooser.accepts(x.name, x.isDir))
            if (r) activate(r.path, r.isDir, r.name, true)
            return
        }
        if (MFileChooser.pathMode && MFileChooser.pathPrefix !== "") {
            const p = MFileChooser.pathPrefix
            const m = pathMatches.find(e => e.name === p) ?? (pathMatches.length === 1 ? pathMatches[0] : null)
            if (m) activate(m.path, m.isDir, m.name, true)
            else if (isSave) {
                MFileChooser.fileName = p
                MFileChooser.query = ""
                nameField.forceActiveFocus()
            }
            return
        }
        if (MFileChooser.pathMode) MFileChooser.query = ""
        confirm()
    }

    function goBack() {
        if (MFileChooser.query !== "") MFileChooser.query = ""
        else cancelled()
    }

    Keys.onReturnPressed: confirm()
    Keys.onEnterPressed: confirm()
    Keys.onEscapePressed: goBack()

    Component.onCompleted: {
        if (isSave) {
            nameField.forceActiveFocus()
            const dot = MFileChooser.fileName.lastIndexOf(".")
            nameField.select(0, dot > 0 ? dot : MFileChooser.fileName.length)
        } else {
            search.forceActiveFocus()
        }
    }

    FolderListModel {
        id: dir
        folder: MFileChooser.folder
        showDirs: true
        showFiles: !MFileChooser.dirMode
        showDirsFirst: true
        showDotAndDotDot: false
        sortCaseSensitive: false
    }

    FolderListModel {
        id: warehouseDir
        folder: MFileChooser.toUrl(MFileChooser.warehouse)
        showDirs: false
        showFiles: true
        showDotAndDotDot: false
    }

    // ---- building blocks ------------------------------------------------------

    // One row in a file list. Delegates fill in the entry* properties.
    component FileRow: ItemDelegate {
        id: row
        property string entryName
        property string entryPath
        property bool entryIsDir
        property date entryModified
        property real entrySize
        property string detail: (entryIsDir ? "Folder" : Util.formatSize(entrySize))
            + " · " + Qt.formatDateTime(entryModified, "dd/MM/yy HH:mm")
        property bool shown: true

        readonly property bool allowed: MFileChooser.accepts(entryName, entryIsDir)
        readonly property bool selected: !entryIsDir && (picker.isSave
            ? entryName === MFileChooser.fileName && MFileChooser.dirname(entryPath) === MFileChooser.folderPath
            : MFileChooser.picked.includes(MFileChooser.toUrl(entryPath)))

        width: ListView.view.width
        height: shown ? 40 : 0
        visible: shown
        hoverEnabled: allowed
        opacity: allowed ? 1 : 0.35
        onClicked: picker.activate(entryPath, entryIsDir, entryName, false)
        onDoubleClicked: picker.activate(entryPath, entryIsDir, entryName, true)

        background: Rectangle {
            radius: 8
            color: row.selected ? Theme.accentBackground : (row.hovered ? "#14ffffff" : "transparent")
            border.width: row.selected ? 1 : 0
            border.color: Theme.blue
        }

        contentItem: Item {
            Text {
                id: rowIcon
                width: 30
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                color: row.allowed ? Theme.accentSecondary : Theme.textColorDisabled
                text: Icons.get(MFileChooser.iconFor(row.entryName, row.entryIsDir))
                font { family: Theme.iconFont; pixelSize: Theme.fontSize }
            }

            Column {
                anchors.left: rowIcon.right
                anchors.leftMargin: 10
                anchors.right: check.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: -2
                Text {
                    width: parent.width
                    color: row.allowed ? Theme.textColor : Theme.textColorDisabled
                    text: row.entryName
                    elide: Text.ElideMiddle
                    font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                }
                Text {
                    width: parent.width
                    color: Qt.lighter(Theme.backgroundColor, 4)
                    text: row.detail
                    elide: Text.ElideMiddle
                    font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                }
            }

            Text {
                id: check
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: row.selected
                text: Icons.get("checkmark.circle.fill")
                color: Theme.brighterBlue
                font { family: Theme.iconFont; pixelSize: Theme.fontSize }
            }
        }
    }

    component SectionTitle: Text {
        color: Qt.lighter(Theme.backgroundColor, 4)
        font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }
    }

    // ---- layout -----------------------------------------------------------------

    // Swallow clicks on empty space; otherwise they reach the island and collapse it.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    }

    Column {
        anchors.fill: parent
        spacing: 10

        // ---- header: requesting app + search -----------------------------
        Item {
            width: parent.width
            height: 40

            Image {
                id: appIcon
                width: 40
                height: 40
                source: MFileChooser.appIcon
                sourceSize: Qt.size(80, 80)
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
            }

            Column {
                anchors.left: appIcon.right
                anchors.leftMargin: 10
                anchors.right: search.left
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                Text {
                    width: parent.width
                    text: MFileChooser.appName
                    elide: Text.ElideRight
                    color: Theme.textColor
                    font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }
                }
                Text {
                    width: parent.width
                    text: MFileChooser.local ? "choose an image"
                        : picker.isSave ? "wants to save a file"
                        : MFileChooser.dirMode ? "wants a folder"
                        : MFileChooser.multiple ? "wants 1 or more files"
                        : "wants a file"
                    color: Qt.lighter(Theme.backgroundColor, 4)
                    elide: Text.ElideRight
                    font { family: Theme.font; pixelSize: Theme.fontSize - 4; bold: true }
                }
            }

            TextField {
                id: search
                anchors.right: parent.right
                width: parent.width - 230
                height: 40
                leftPadding: 40
                rightPadding: 64
                text: MFileChooser.query
                placeholderText: "Search everywhere, or type / for a path"
                color: Theme.textColor
                placeholderTextColor: Qt.alpha(Theme.textColor, 0.5)
                font { family: Theme.font; pixelSize: Theme.fontSize - 2 }

                onTextEdited: MFileChooser.query = text
                onAccepted: picker.enter()
                Keys.onEscapePressed: picker.goBack()
                Keys.onTabPressed: picker.complete()

                background: Rectangle {
                    radius: 12
                    color: search.activeFocus ? Theme.accentBackgroundDark : Theme.backgroundColor
                    border.color: search.activeFocus ? Qt.lighter(Theme.accentBackground, 3) : Theme.backgroundColor
                    border.width: search.activeFocus ? 1 : 0
                }

                Text {
                    text: Icons.get(MFileChooser.pathMode ? "folder.fill" : "magnifyingglass")
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.lighter(Theme.backgroundColor, 4)
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize }
                }

                Rectangle {
                    width: 40
                    height: 24
                    radius: 8
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.darker(Theme.backgroundColor, 1.2)
                    border.width: 2
                    border.color: Theme.border
                    Text {
                        text: MFileChooser.pathMode ? "tab" : "esc"
                        anchors.centerIn: parent
                        color: Qt.lighter(Theme.backgroundColor, 4)
                        font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                    }
                }
            }
        }

        // ---- lens (the app's file filter), click to toggle -------------------
        Item {
            width: parent.width
            height: 30

            Rectangle {
                id: lensPill
                readonly property bool on: MFileChooser.lensActive
                readonly property bool usable: MFileChooser.lens !== null && !MFileChooser.dirMode
                readonly property var tokens: usable ? MFileChooser.lensTokens : []

                // How many tags fit before "+N". The font is monospaced, so width ~ characters.
                readonly property real maxWidth: parent.width - lensHint.implicitWidth - 24
                readonly property int shownTags: {
                    const room = maxWidth - (lensContent.x + lensName.implicitWidth + 12 + lensContent.spacing)
                    const cw = charMetrics.advanceWidth
                    let used = 0, n = 0
                    for (let i = 0; i < tokens.length; i++) {
                        const w = tokens[i].length * cw + 14 + lensContent.spacing
                        const reserve = i < tokens.length - 1 ? 4 * cw + 14 : 0   // room for "+N"
                        if (used + w + reserve > room) break
                        used += w
                        n++
                    }
                    return n
                }
                readonly property int hiddenTags: tokens.length - shownTags

                TextMetrics {
                    id: charMetrics
                    text: "m"
                    font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                }

                width: Math.min(maxWidth, lensContent.x + lensContent.implicitWidth + 12)
                height: 30
                radius: 15
                clip: true
                color: on ? Theme.darkBlue : (lensArea.containsMouse && usable ? Theme.backgroundColorSecondary : Theme.backgroundColor)
                border.color: on ? Theme.blue : Theme.border
                border.width: 1
                Behavior on color { ColorAnimation { duration: Theme.animFast } }
                Behavior on width { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

                Text {
                    id: lensDot
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    text: Icons.get(lensPill.on ? "circle.fill" : "circle")
                    color: lensPill.on ? Theme.brighterBlue : Theme.textColorSecondary
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 6 }
                    layer.enabled: lensPill.on
                    layer.effect: MultiEffect {
                        shadowEnabled: true
                        shadowColor: Theme.brighterBlue
                        shadowBlur: 1.0
                        shadowHorizontalOffset: 0
                        shadowVerticalOffset: 0
                    }
                }

                Row {
                    id: lensContent
                    x: 30
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 5

                    Text {
                        id: lensName
                        anchors.verticalCenter: parent.verticalCenter
                        rightPadding: 3
                        text: lensPill.usable ? "Lens · " + MFileChooser.lensName : "Lens · All files"
                        color: lensPill.on ? Theme.brighterBlue : Theme.textColorSecondary
                        font { family: Theme.font; pixelSize: Theme.fontSize - 4; bold: true }
                    }

                    Repeater {
                        model: lensPill.tokens.slice(0, lensPill.shownTags)
                            .concat(lensPill.hiddenTags > 0 ? ["+" + lensPill.hiddenTags] : [])

                        delegate: Rectangle {
                            id: tag
                            required property string modelData
                            anchors.verticalCenter: parent.verticalCenter
                            width: tagText.implicitWidth + 14
                            height: 20
                            radius: 10
                            color: lensPill.on ? Qt.alpha(Theme.brighterBlue, 0.14) : Qt.alpha(Theme.textColor, 0.06)
                            Text {
                                id: tagText
                                anchors.centerIn: parent
                                text: tag.modelData
                                color: lensPill.on ? Theme.brighterBlue : Theme.textColorSecondary
                                font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                            }
                        }
                    }
                }

                MouseArea {
                    id: lensArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: lensPill.usable ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (lensPill.usable) MFileChooser.lensOn = !MFileChooser.lensOn
                }

                // Full list when some tags didn't fit.
                ToolTip {
                    visible: lensArea.containsMouse && lensPill.hiddenTags > 0
                    delay: 300
                    y: lensPill.height + 6
                    contentItem: Text {
                        text: lensPill.tokens.join("  ")
                        wrapMode: Text.Wrap
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                    }
                    background: Rectangle {
                        radius: 10
                        color: Theme.backgroundColorSecondary
                        border.color: Theme.border
                    }
                }
            }

            Text {
                id: lensHint
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                visible: lensPill.usable
                text: lensPill.on ? "Other files are greyed out · click to show all" : "Showing every file · click to filter"
                color: Theme.textColorSecondary
                font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.backgroundColor }

        // ---- sidebar + content --------------------------------------------
        Row {
            width: parent.width
            height: 450
            spacing: 20

            ListView {
                id: categories
                width: 175
                height: parent.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                model: [
                    { header: "FOR YOU" },
                    { key: "suggestions", label: "Suggestions", icon: "sparkles" },

                    { header: "PLACES" },
                    { label: "Home",      icon: "house.fill",                     path: picker.home },
                    { label: "Desktop",   icon: "display",                        path: picker.home + "/Desktop" },
                    { label: "Documents", icon: "document.fill",                  path: picker.home + "/Documents" },
                    { label: "Downloads", icon: "tray.and.arrow.down.fill",       path: picker.home + "/Downloads" },
                    { label: "Music",     icon: "music.pages.fill",               path: picker.home + "/Music" },
                    { label: "Pictures",  icon: "photo.on.rectangle.angled.fill", path: picker.home + "/Pictures" },
                    { label: "Videos",    icon: "movieclapper.fill",              path: picker.home + "/Videos" },

                    { header: "ROOT" },
                    { label: "My Computer", icon: "macstudio.fill", path: "/" },

                    { header: "DRIVES" },
                    { label: "NovaMK2",    icon: "externaldrive.fill", path: "/run/media/cinnamon/NovaMK2" },
                    { label: "SteamLinux", icon: "externaldrive.fill", path: "/run/media/cinnamon/SteamLinux" }
                ]

                delegate: Item {
                    id: entry
                    required property var modelData
                    readonly property bool isHeader: modelData.header !== undefined
                    readonly property bool selected: !isHeader && !MFileChooser.searchMode && (modelData.key === "suggestions"
                        ? MFileChooser.page === "suggestions"
                        : MFileChooser.page === "browse" && MFileChooser.folderPath === modelData.path)

                    width: categories.width
                    height: isHeader ? 26 : 32

                    Text {
                        visible: entry.isHeader
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        text: entry.modelData.header ?? ""
                        color: Theme.textColorSecondary
                        font { family: Theme.font; pixelSize: Theme.fontSize - 4; bold: true }
                    }

                    Rectangle {
                        visible: !entry.isHeader
                        anchors.fill: parent
                        anchors.topMargin: 1
                        anchors.bottomMargin: 1
                        radius: 8
                        color: entry.selected ? Theme.accentBackground
                             : hover.hovered ? Theme.backgroundColor
                             : "transparent"

                        // Fixed-width, centred icon column so every label starts at the same x.
                        Text {
                            id: catIcon
                            width: 24
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            text: entry.isHeader ? "" : Icons.get(entry.modelData.icon)
                            color: entry.selected ? Theme.brighterBlue
                                 : hover.hovered ? Theme.textColor
                                 : Qt.lighter(Theme.textColorSecondary, 1.2)
                            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 2 }
                        }
                        Text {
                            anchors.left: catIcon.right
                            anchors.leftMargin: 10
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: entry.modelData.label ?? ""
                            color: entry.selected || hover.hovered ? Theme.textColor : Qt.lighter(Theme.textColorSecondary, 1.2)
                            font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                MFileChooser.query = ""
                                if (entry.modelData.key === "suggestions") MFileChooser.page = "suggestions"
                                else MFileChooser.navigate(entry.modelData.path)
                            }
                        }
                        HoverHandler { id: hover }
                    }
                }
            }

            Item {
                width: parent.width - categories.width - parent.spacing
                height: parent.height

                // ---- search results --------------------------------------------
                Column {
                    anchors.fill: parent
                    spacing: 10
                    visible: MFileChooser.searchMode

                    Item {
                        width: parent.width
                        height: 25
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: MFileChooser.searching && MFileChooser.results.length === 0 ? "Searching…"
                                : MFileChooser.results.length === 0 ? "No results for “" + MFileChooser.query.trim() + "”"
                                : MFileChooser.results.length + " results in Home"
                            color: Qt.lighter(Theme.textColorSecondary, 1.2)
                            font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                        }
                    }

                    Rectangle { width: parent.width; height: 1; color: Theme.backgroundColor }

                    ListView {
                        width: parent.width
                        height: parent.height - 36
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: MFileChooser.results
                        delegate: FileRow {
                            required property var modelData
                            entryName: modelData.name
                            entryPath: modelData.path
                            entryIsDir: modelData.isDir
                            entryModified: modelData.modified
                            entrySize: modelData.size
                            detail: MFileChooser.tildify(MFileChooser.dirname(modelData.path))
                        }
                    }
                }

                // ---- suggestions -----------------------------------------------
                Column {
                    anchors.fill: parent
                    spacing: 10
                    visible: !MFileChooser.searchMode && MFileChooser.page === "suggestions"

                    SectionTitle {
                        text: MFileChooser.appFolder
                            ? "CONTINUE WHERE " + MFileChooser.appName.toUpperCase() + " LEFT OFF"
                            : "CONTINUE WHERE YOU LEFT OFF"
                    }

                    Rectangle {
                        id: resumeCard
                        readonly property string path: MFileChooser.resumeFolder
                        width: parent.width
                        height: 72
                        radius: 16
                        color: resumeArea.containsMouse ? Theme.backgroundColorSecondary : Theme.backgroundColor
                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        FolderListModel {
                            id: resumeDir
                            folder: MFileChooser.toUrl(resumeCard.path)
                            showDotAndDotDot: false
                        }

                        Rectangle {
                            id: resumeIcon
                            width: 48
                            height: 48
                            radius: 12
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            color: Theme.accentBackground
                            Text {
                                anchors.centerIn: parent
                                text: Icons.get("folder.fill")
                                color: Theme.brighterBlue
                                font { family: Theme.iconFont; pixelSize: Theme.fontSize + 4 }
                            }
                        }

                        Column {
                            anchors.left: resumeIcon.right
                            anchors.leftMargin: 14
                            anchors.right: resumeArrow.left
                            anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Text {
                                width: parent.width
                                text: resumeCard.path === picker.home ? "Home" : resumeCard.path.replace(/^.*\//, "") || "/"
                                elide: Text.ElideRight
                                color: Theme.textColor
                                font { family: Theme.font; pixelSize: Theme.fontSize; bold: true }
                            }
                            Text {
                                width: parent.width
                                text: MFileChooser.tildify(resumeCard.path) + " · " + resumeDir.count + " items"
                                elide: Text.ElideMiddle
                                color: Qt.lighter(Theme.backgroundColor, 4)
                                font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                            }
                        }

                        Text {
                            id: resumeArrow
                            anchors.right: parent.right
                            anchors.rightMargin: 18
                            anchors.verticalCenter: parent.verticalCenter
                            text: Icons.get("chevron.right")
                            color: Theme.textColorSecondary
                            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 2 }
                        }

                        MouseArea {
                            id: resumeArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: MFileChooser.navigate(resumeCard.path)
                        }
                    }

                    Item { width: 1; height: 14 }

                    SectionTitle { text: "WAREHOUSE" }

                    Item {
                        width: parent.width
                        height: parent.height - y

                        SectionTitle {
                            anchors.centerIn: parent
                            visible: warehouseDir.count === 0
                            text: "Your Warehouse is empty."
                        }

                        ListView {
                            anchors.fill: parent
                            visible: warehouseDir.count > 0
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            model: warehouseDir
                            delegate: FileRow {
                                required property string fileName
                                required property string filePath
                                required property bool fileIsDir
                                required property date fileModified
                                required property real fileSize
                                entryName: fileName
                                entryPath: filePath
                                entryIsDir: fileIsDir
                                entryModified: fileModified
                                entrySize: fileSize
                            }
                        }
                    }
                }

                // ---- folder browser ------------------------------------------
                Column {
                    anchors.fill: parent
                    spacing: 10
                    visible: !MFileChooser.searchMode && MFileChooser.page === "browse"

                    Item {
                        width: parent.width
                        height: 25

                        // breadcrumbs
                        Flickable {
                            id: flick
                            anchors.left: parent.left
                            anchors.right: countText.left
                            anchors.rightMargin: 12
                            height: parent.height
                            clip: true
                            contentWidth: crumbs.implicitWidth + 10
                            contentHeight: height
                            flickableDirection: Flickable.HorizontalFlick
                            boundsBehavior: Flickable.StopAtBounds

                            function scrollToEnd() {
                                contentX = Math.max(0, contentWidth - width)
                            }
                            // Keep the current (last) folder visible
                            onContentWidthChanged: scrollToEnd()
                            onWidthChanged: scrollToEnd()

                            // Vertical wheel scrolls horizontally
                            WheelHandler {
                                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                onWheel: event => {
                                    const d = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x
                                    flick.contentX = Util.clamp(flick.contentX - d, 0, Math.max(0, flick.contentWidth - flick.width))
                                }
                            }

                            Row {
                                id: crumbs
                                x: 10
                                height: parent.height
                                spacing: 4

                                Repeater {
                                    model: {
                                        // "/home/me/Pictures/x" -> [Home, Pictures, x] with their paths
                                        const p = MFileChooser.folderPath
                                        const home = picker.home
                                        const out = []
                                        let acc = ""
                                        let rest = p
                                        if (p === home || p.startsWith(home + "/")) {
                                            out.push({ label: "Home", path: home })
                                            acc = home
                                            rest = p.slice(home.length)
                                        } else {
                                            out.push({ label: "/", path: "/" })
                                        }
                                        for (const part of rest.split("/")) {
                                            if (part === "") continue
                                            acc = acc.replace(/\/$/, "") + "/" + part
                                            out.push({ label: part, path: acc })
                                        }
                                        return out
                                    }

                                    delegate: Row {
                                        id: seg
                                        required property var modelData
                                        required property int index
                                        height: crumbs.height
                                        spacing: 4

                                        Text {
                                            visible: seg.index > 0
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: Icons.get("chevron.right")
                                            color: Theme.textColorSecondary
                                            font { family: Theme.iconFont; pixelSize: Theme.fontSize - 6 }
                                        }

                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            implicitWidth: label.implicitWidth + 10
                                            implicitHeight: label.implicitHeight + 2
                                            radius: 6
                                            color: crumbArea.containsMouse ? Theme.backgroundColor : "transparent"

                                            Text {
                                                id: label
                                                anchors.centerIn: parent
                                                text: seg.modelData.label
                                                color: crumbArea.containsMouse ? Theme.textColor : Qt.lighter(Theme.textColorSecondary, 1.2)
                                                font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                                            }

                                            MouseArea {
                                                id: crumbArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                onClicked: MFileChooser.open(seg.modelData.path)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            id: countText
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: MFileChooser.pathMissing ? "No such folder"
                                : MFileChooser.pathMode && MFileChooser.pathPrefix !== "" ? picker.pathMatches.length + " matches"
                                : dir.count + " items"
                            color: MFileChooser.pathMissing ? Theme.orange : Qt.lighter(Theme.backgroundColor, 4)
                            font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                        }
                    }

                    Rectangle { width: parent.width; height: 1; color: Theme.backgroundColor }

                    Item {
                        width: parent.width
                        height: parent.height - 36

                        SectionTitle {
                            anchors.centerIn: parent
                            visible: dir.status === FolderListModel.Ready && (dir.count === 0 || picker.pathMatches.length === 0)
                            text: dir.count === 0 ? "This folder is empty." : "Nothing here starts with “" + MFileChooser.pathPrefix + "”"
                        }

                        ListView {
                            anchors.fill: parent
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            model: dir
                            delegate: FileRow {
                                required property string fileName
                                required property string filePath
                                required property bool fileIsDir
                                required property date fileModified
                                required property real fileSize
                                entryName: fileName
                                entryPath: filePath
                                entryIsDir: fileIsDir
                                entryModified: fileModified
                                entrySize: fileSize
                                shown: picker.matchesPrefix(fileName)
                            }
                        }
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.backgroundColor }

        // ---- footer: what will be returned + buttons -------------------------
        Item {
            width: parent.width
            height: 40

            Row {
                id: buttons
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                PillButton {
                    label: "Cancel"
                    onClicked: picker.cancelled()
                }
                PillButton {
                    primary: true
                    active: picker.canConfirm
                    tint: MFileChooser.askOverwrite ? Theme.red : Theme.accent
                    label: MFileChooser.askOverwrite ? "Replace"
                        : MFileChooser.acceptLabel + (MFileChooser.picked.length > 1 ? " " + MFileChooser.picked.length : "")
                    onClicked: picker.confirm()
                }
            }

            Item {
                anchors.left: parent.left
                anchors.right: buttons.left
                anchors.rightMargin: 16
                height: parent.height

                // -- save: name + destination --
                Row {
                    visible: picker.isSave
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    spacing: 10

                    TextField {
                        id: nameField
                        width: Math.min(320, parent.width * 0.55)
                        height: 34
                        leftPadding: 12
                        text: MFileChooser.fileName
                        placeholderText: "File name"
                        color: Theme.textColor
                        placeholderTextColor: Qt.alpha(Theme.textColor, 0.5)
                        font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                        onTextEdited: {
                            MFileChooser.fileName = text
                            MFileChooser.askOverwrite = false
                        }
                        onAccepted: picker.confirm()
                        Keys.onEscapePressed: picker.goBack()

                        background: Rectangle {
                            radius: 10
                            color: nameField.activeFocus ? Theme.accentBackgroundDark : Theme.backgroundColor
                            border.color: MFileChooser.askOverwrite ? Theme.red
                                : nameField.activeFocus ? Qt.lighter(Theme.accentBackground, 3) : Theme.backgroundColor
                            border.width: 1
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - nameField.width - parent.spacing
                        elide: Text.ElideMiddle
                        text: MFileChooser.askOverwrite ? "Already exists. Replace it?"
                            : "in " + MFileChooser.tildify(MFileChooser.folderPath)
                        color: MFileChooser.askOverwrite ? Theme.red : Theme.textColorSecondary
                        font { family: Theme.font; pixelSize: Theme.fontSize - 3; bold: MFileChooser.askOverwrite }
                    }
                }

                // -- folder: the folder that will be returned --
                Row {
                    visible: !picker.isSave && MFileChooser.dirMode
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    spacing: 10
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Icons.get("folder.fill")
                        color: Theme.accentSecondary
                        font { family: Theme.iconFont; pixelSize: Theme.fontSize }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 30
                        elide: Text.ElideMiddle
                        text: MFileChooser.tildify(MFileChooser.folderPath)
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
                    }
                }

                // -- open: picked files as removable chips --
                Text {
                    visible: !picker.isSave && !MFileChooser.dirMode && MFileChooser.picked.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: MFileChooser.multiple ? "Click files to select them, double click to open right away"
                                                : "Click a file to select it, double click to open it"
                    color: Theme.textColorSecondary
                    font { family: Theme.font; pixelSize: Theme.fontSize - 3 }
                }

                // Chips for as many files as fit, then "+N" which opens the full list.
                Row {
                    id: chips
                    visible: !picker.isSave && !MFileChooser.dirMode && MFileChooser.picked.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    function chipWidth(name) {
                        return Math.min(220, name.length * chipMetrics.advanceWidth + 74)
                    }
                    readonly property int shown: {
                        const all = MFileChooser.picked
                        const room = parent.width
                        let used = 0, n = 0
                        for (let i = 0; i < all.length; i++) {
                            const w = chipWidth(MFileChooser.toPath(all[i]).replace(/^.*\//, "")) + spacing
                            const reserve = i < all.length - 1 ? 90 : 0   // room for the "+N" chip
                            if (used + w + reserve > room) break
                            used += w
                            n++
                        }
                        return n
                    }
                    readonly property int hidden: MFileChooser.picked.length - shown

                    TextMetrics {
                        id: chipMetrics
                        text: "m"
                        font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                    }

                    Repeater {
                        model: MFileChooser.picked.slice(0, chips.shown)

                        delegate: Rectangle {
                            id: chip
                            required property string modelData
                            readonly property string name: MFileChooser.toPath(modelData).replace(/^.*\//, "")
                            anchors.verticalCenter: parent.verticalCenter
                            width: chips.chipWidth(name)
                            height: 30
                            radius: 15
                            color: Theme.accentBackground
                            border.color: Theme.blue
                            border.width: 1

                            Text {
                                id: chipIcon
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: Icons.get(MFileChooser.iconFor(chip.name, false))
                                color: Theme.brighterBlue
                                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 4 }
                            }
                            Text {
                                anchors.left: chipIcon.right
                                anchors.leftMargin: 6
                                anchors.right: chipClose.left
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                text: chip.name
                                elide: Text.ElideMiddle
                                color: Theme.textColor
                                font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                            }
                            Text {
                                id: chipClose
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: Icons.get("xmark")
                                color: closeArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 6 }
                                MouseArea {
                                    id: closeArea
                                    anchors.fill: parent
                                    anchors.margins: -6
                                    hoverEnabled: true
                                    onClicked: MFileChooser.togglePick(chip.modelData)
                                }
                            }
                        }
                    }

                    // "+N" / opens the list of everything selected
                    Rectangle {
                        visible: chips.hidden > 0 || MFileChooser.pickedListOpen
                        anchors.verticalCenter: parent.verticalCenter
                        width: moreText.implicitWidth + moreIcon.implicitWidth + 30
                        height: 30
                        radius: 15
                        color: MFileChooser.pickedListOpen ? Theme.accentBackground
                             : moreArea.containsMouse ? Theme.backgroundColorTertiary : Theme.backgroundColor
                        border.color: MFileChooser.pickedListOpen ? Theme.blue : Theme.border
                        border.width: 1

                        Row {
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                id: moreText
                                anchors.verticalCenter: parent.verticalCenter
                                text: chips.hidden > 0 ? "+" + chips.hidden : "All"
                                color: Theme.textColor
                                font { family: Theme.font; pixelSize: Theme.fontSize - 4; bold: true }
                            }
                            Text {
                                id: moreIcon
                                anchors.verticalCenter: parent.verticalCenter
                                text: Icons.get(MFileChooser.pickedListOpen ? "chevron.down" : "chevron.up")
                                color: Theme.textColorSecondary
                                font { family: Theme.iconFont; pixelSize: Theme.fontSize - 6 }
                            }
                        }
                        MouseArea {
                            id: moreArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: MFileChooser.pickedListOpen = !MFileChooser.pickedListOpen
                        }
                    }
                }
            }
        }
    }

    // ---- everything selected, opened from the "+N" chip ------------------------
    Rectangle {
        id: pickedList
        visible: MFileChooser.pickedListOpen && MFileChooser.picked.length > 0 && !picker.isSave
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 52
        width: 480
        height: Math.min(pickedView.contentHeight + 52, 330)
        radius: 16
        color: Theme.backgroundColorSecondary
        border.color: Theme.border
        border.width: 1
        z: 10

        // keep clicks inside the list from reaching what's under it
        MouseArea { anchors.fill: parent }

        Item {
            id: listHeader
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 40

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                text: MFileChooser.picked.length + " selected"
                color: Theme.textColor
                font { family: Theme.font; pixelSize: Theme.fontSize - 2; bold: true }
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                text: "Clear all"
                color: clearArea.containsMouse ? Theme.red : Theme.textColorSecondary
                font { family: Theme.font; pixelSize: Theme.fontSize - 4 }
                MouseArea {
                    id: clearArea
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: MFileChooser.picked = []
                }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.border }
        }

        ListView {
            id: pickedView
            anchors.top: listHeader.bottom
            anchors.topMargin: 6
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 6
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: MFileChooser.picked

            delegate: Rectangle {
                id: pickedRow
                required property string modelData
                readonly property string path: MFileChooser.toPath(modelData)
                readonly property string name: path.replace(/^.*\//, "")
                width: ListView.view.width
                height: 40
                radius: 10
                color: rowHover.hovered ? Theme.backgroundColorTertiary : "transparent"
                HoverHandler { id: rowHover }

                Text {
                    id: rowIcon
                    width: 30
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: Icons.get(MFileChooser.iconFor(pickedRow.name, false))
                    color: Theme.accentSecondary
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize }
                }
                Column {
                    anchors.left: rowIcon.right
                    anchors.leftMargin: 8
                    anchors.right: removeIcon.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: -2
                    Text {
                        width: parent.width
                        text: pickedRow.name
                        elide: Text.ElideMiddle
                        color: Theme.textColor
                        font { family: Theme.font; pixelSize: Theme.fontSize - 3 }
                    }
                    Text {
                        width: parent.width
                        text: MFileChooser.tildify(MFileChooser.dirname(pickedRow.path))
                        elide: Text.ElideMiddle
                        color: Qt.lighter(Theme.backgroundColor, 4)
                        font { family: Theme.font; pixelSize: Theme.fontSize - 5 }
                    }
                }
                Text {
                    id: removeIcon
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: Icons.get("xmark.circle.fill")
                    color: removeArea.containsMouse ? Theme.textColor : Theme.textColorSecondary
                    font { family: Theme.iconFont; pixelSize: Theme.fontSize - 2 }
                    MouseArea {
                        id: removeArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: MFileChooser.togglePick(pickedRow.modelData)
                    }
                }
            }
        }
    }
}
