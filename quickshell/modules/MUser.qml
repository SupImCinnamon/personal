pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// User profile bits that outlive the panel (currently the avatar).
Singleton {
    id: root

    readonly property string fallback: "file://" + Quickshell.env("HOME") + "/Desktop/face.png"
    readonly property string avatar: store.avatar || fallback

    function setAvatar(url) {
        store.avatar = url || ""
    }

    FileView {
        path: Quickshell.statePath("user.json")
        printErrors: false
        onAdapterUpdated: writeAdapter()

        JsonAdapter {
            id: store
            property string avatar: ""
        }
    }
}
