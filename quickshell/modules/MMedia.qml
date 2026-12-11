pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// Spotify player, cava levels, album-art accent colour and position polling.
Singleton {
    id: root

    readonly property MprisPlayer player: Mpris.players.values.find(p => p.identity === "Spotify") ?? null
    readonly property bool playing: player !== null && player.playbackState === MprisPlaybackState.Playing

    // Set by Island while the media view is expanded, for a smooth seek bar / lyrics.
    property bool precisePosition: false

    // ---- cava -------------------------------------------------------------
    readonly property int barCount: 6
    property var levels: zeroLevels()

    function zeroLevels() {
        return new Array(barCount).fill(0)
    }

    readonly property string cavaConfig: [
        "[general]",
        "bars = " + barCount,
        "framerate = 30",
        "[output]",
        "method = raw",
        "raw_target = /dev/stdout",
        "data_format = ascii",
        "ascii_max_range = 1000",
        "bar_delimiter = 59",
    ].join("\\n")

    Process {
        id: cava
        command: ["bash", "-c", "cava -p <(printf '" + root.cavaConfig + "\\n')"]
        onRunningChanged: if (!running) root.levels = root.zeroLevels()

        stdout: SplitParser {
            onRead: data => {
                const tokens = data.trim().split(";")
                if (tokens.length === 0 || tokens[0] === "") return
                const next = []
                let changed = false
                for (let i = 0; i < root.barCount; i++) {
                    const v = Math.round(Math.max(0, Math.min(1, (parseInt(tokens[i]) || 0) / 1000)) * 50) / 50
                    next.push(v)
                    if (v !== root.levels[i]) changed = true
                }
                if (!changed) return
                root.levels = next
            }
        }
    }

    // cava only runs while something is playing; restart it if it dies.
    onPlayingChanged: cava.running = playing
    Timer {
        interval: 2000
        repeat: true
        running: root.playing && !cava.running
        onTriggered: cava.running = true
    }

    // ---- position ---------------------------------------------------------
    // Mpris doesn't emit positionChanged on its own while playing.
    Timer {
        interval: root.precisePosition ? 250 : 1000
        repeat: true
        running: root.playing
        onTriggered: root.player.positionChanged()
    }

    // ---- accent colour from album art -------------------------------------
    // ColorQuantizer can't load remote URLs, so remote art is downloaded first.
    readonly property string artPath: Quickshell.env("XDG_RUNTIME_DIR") + "/island-track-art"

    readonly property color accent: {
        const cols = quant.colors
        if (!cols || cols.length === 0) return "white"
        let best = cols[0], bestScore = -1
        for (const c of cols) {
            const score = c.hsvSaturation * c.hsvValue
            if (score > bestScore) { best = c; bestScore = score }
        }
        return Qt.hsva(best.hsvHue, best.hsvSaturation, Math.max(0.75, best.hsvValue), 1)
    }

    ColorQuantizer {
        id: quant
        depth: 3
        rescaleSize: 64
    }

    function refreshArt() {
        const url = player?.trackArtUrl ?? ""
        if (!url) {
            quant.source = ""
        } else if (url.startsWith("file://")) {
            quant.source = url
        } else {
            artFetch.url = url
            if (artFetch.running) artFetch.pending = true
            else artFetch.running = true
        }
    }

    onPlayerChanged: refreshArt()
    Connections {
        target: root.player
        function onTrackArtUrlChanged() { root.refreshArt() }
    }

    Process {
        id: artFetch
        property string url
        property bool pending: false
        command: ["curl", "-sfL", "--max-time", "10", "-o", root.artPath, url]
        onExited: code => {
            if (pending) {
                pending = false
                Qt.callLater(() => artFetch.running = true)
                return
            }
            if (code !== 0) return
            quant.source = ""
            quant.source = "file://" + root.artPath
        }
    }

    Component.onCompleted: {
        cava.running = playing
        refreshArt()
    }
}
