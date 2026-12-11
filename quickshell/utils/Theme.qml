pragma Singleton
import QtQuick
import Quickshell

Singleton {
    readonly property string font: "SF Mono"
    readonly property string iconFont: ".SF Symbols Fallback"
    readonly property int fontSize: 16
    readonly property int fontSizeBig: 28

    readonly property color textColor: "#ffffff"
    readonly property color textColorSecondary: Qt.darker("#A0A0A0", 1.2)
    readonly property color textColorDisabled: "#707070"
    readonly property color pillColor: "#000000"
    readonly property color backgroundColor: "#1A1A1A"
    readonly property color backgroundColorSecondary: "#242424"
    readonly property color backgroundColorTertiary: "#2A2A2A"
    readonly property color border: "#333333"
    readonly property color accent: "#378ADD"
    readonly property color accentSecondary: "#85B7EB"
    readonly property color accentBackground: "#11243b"
    readonly property color accentBackgroundDark: "#131b29"

    readonly property color blue: "#0e549f"
    readonly property color brighterBlue: "#64d2ff"
    readonly property color brightBlue: "#4187ac"
    readonly property color darkBlue: "#12253f"
    readonly property color darkerBlue: "#131c2a"

    readonly property color green: "#3cce5f"
    readonly property color red: "#ff4e46"
    readonly property color orange: "#ff9f0a"

    readonly property int animFast: 150
}
