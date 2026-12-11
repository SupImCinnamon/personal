import Quickshell
import QtQuick
import qs.bar
import qs.ipc
import qs.modules
import qs.wallpaper
import qs.components

ShellRoot {
    DynamicIsland {}
    EmailCodeSecureOverlay {}

    IslandIPC {}
    AssistantIPC {}
    QuickActions {}
    //Wallpaper {}

    // Singletons are only created when first used. These ones listen for outside
    // events (notifications, portal requests), so they must exist from startup.
    Component.onCompleted: {
        MNotifications
        MFileChooser
        MScreencast
    }
}
