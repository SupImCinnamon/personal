pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Current weather + 3-day forecast for Uccle, from Open-Meteo (no API key).
Singleton {
    id: root

    readonly property string place: "Uccle"
    readonly property real latitude: 50.802
    readonly property real longitude: 4.333

    property string status: "loading"   // loading | ok | error
    property real currentTemp: NaN
    property int currentCode: -1
    property real todayMax: NaN
    property real todayMin: NaN
    property var forecast: []
    property double lastFetchAt: 0
    property bool stale: false

    readonly property bool hasData: status === "ok" && !isNaN(currentTemp)
    readonly property string tempText: hasData ? Math.round(currentTemp) + "°" : "—°"
    readonly property string condition: status === "error" ? "Offline"
        : status === "loading" ? "Loading…"
        : describe(currentCode)
    readonly property string rangeText: hasData
        ? "H " + Math.round(todayMax) + "°   L " + Math.round(todayMin) + "°" : ""
    readonly property string currentIcon: iconFor(currentCode)

    function refresh(force) {
        const now = Date.now()
        if (fetchProc.running) return
        if (!force && status === "ok" && now - lastFetchAt < 15 * 60 * 1000) return
        lastFetchAt = now
        if (status !== "ok") status = "loading"
        fetchProc.running = true
    }

    function fail() {
        if (root.hasData) root.stale = true
        else root.status = "error"
    }

    Process {
        id: fetchProc
        command: ["curl", "-sf", "--max-time", "10",
            "https://api.open-meteo.com/v1/forecast"
            + "?latitude=" + root.latitude + "&longitude=" + root.longitude
            + "&current=temperature_2m,weather_code"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min"
            + "&timezone=auto&forecast_days=4"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const o = JSON.parse(text)
                    root.currentTemp = o.current.temperature_2m
                    root.currentCode = o.current.weather_code
                    root.todayMax = o.daily.temperature_2m_max[0]
                    root.todayMin = o.daily.temperature_2m_min[0]

                    const days = []
                    for (let i = 1; i < o.daily.time.length && i <= 3; i++) {
                        const d = new Date(o.daily.time[i] + "T12:00:00")
                        days.push({
                            label: Qt.formatDate(d, "ddd"),
                            code: o.daily.weather_code[i],
                            max: o.daily.temperature_2m_max[i]
                        })
                    }
                    root.forecast = days
                    root.status = "ok"
                    root.stale = false
                } catch (e) {
                    root.fail()
                }
            }
        }

        stderr: StdioCollector {}
        onExited: (code, status) => { if (code !== 0) root.fail() }
    }

    Timer {
        interval: 15 * 60 * 1000
        repeat: true
        running: root.status === "ok"
        onTriggered: root.refresh(true)
    }

    function iconFor(code) {
        if (code === 0) return "sun.max.fill"
        if (code === 1 || code === 2) return "cloud.sun.fill"
        if (code === 3) return "cloud.fill"
        if (code === 45 || code === 48) return "cloud.fog.fill"
        if (code >= 51 && code <= 57) return "cloud.drizzle.fill"
        if (code >= 61 && code <= 67) return "cloud.rain.fill"
        if ((code >= 71 && code <= 77) || code === 85 || code === 86) return "cloud.snow.fill"
        if (code >= 80 && code <= 82) return "cloud.heavyrain.fill"
        if (code >= 95) return "cloud.bolt.rain.fill"
        return "cloud.sun.fill"
    }

    function describe(code) {
        if (code === 0) return "Clear"
        if (code === 1) return "Mainly clear"
        if (code === 2) return "Partly cloudy"
        if (code === 3) return "Overcast"
        if (code === 45 || code === 48) return "Fog"
        if (code >= 51 && code <= 55) return "Drizzle"
        if (code === 56 || code === 57) return "Freezing drizzle"
        if (code >= 61 && code <= 65) return "Rain"
        if (code === 66 || code === 67) return "Freezing rain"
        if (code >= 71 && code <= 75) return "Snow"
        if (code === 77) return "Snow grains"
        if (code >= 80 && code <= 82) return "Rain showers"
        if (code === 85 || code === 86) return "Snow showers"
        if (code === 95) return "Thunderstorm"
        if (code === 96 || code === 99) return "Thunderstorm with hail"
        return "—"
    }
}
