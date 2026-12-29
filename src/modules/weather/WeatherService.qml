pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

// Shared weather state for the bar indicator and its popup.
//
// Fetches Open-Meteo with curl: one request returns current conditions, an
// hourly forecast (temperature, weather code, precipitation probability) and
// a 7-day daily forecast (weather code, min/max temperature). No API key is
// needed; responses are cached in this singleton and only re-fetched once
// `refreshInterval` has elapsed since the last successful fetch.
Singleton {
    id: root

    // Open-Meteo request parameters (from the user config)
    property string latitude: Config.settings.modules.weather.latitude
    property string longitude: Config.settings.modules.weather.longitude
    property string units: Config.settings.modules.weather.units

    // Minimum time between API fetches (milliseconds). Default: 30 minutes.
    property int refreshInterval: 1800000

    // Cached response, kept until a later refresh overwrites it
    property var rawData: null
    property bool failed: false
    property bool fetching: false

    // Timestamp (Date.now()) of the last successful fetch; 0 = never fetched
    property int lastFetch: 0

    readonly property bool available: root.rawData !== null && root.rawData.current !== undefined
    readonly property bool imperial: root.units === "imperial"
    readonly property bool stale: root.lastFetch === 0 || (Date.now() - root.lastFetch) >= root.refreshInterval

    // Current conditions
    readonly property int temp: root.available ? Math.round(root.rawData.current.temperature_2m) : 0
    readonly property int feelsLike: root.available ? Math.round(root.rawData.current.apparent_temperature) : 0
    readonly property int humidity: root.available ? Math.round(root.rawData.current.relative_humidity_2m) : 0
    readonly property real windSpeed: root.available ? root.rawData.current.wind_speed_10m : 0
    readonly property real windGust: root.available ? root.rawData.current.wind_gusts_10m : 0
    readonly property int windDeg: root.available ? root.rawData.current.wind_direction_10m : 0
    readonly property int weatherCode: root.available ? root.rawData.current.weather_code : -1
    readonly property bool isDay: root.available ? root.rawData.current.is_day === 1 : true
    readonly property string description: root.available ? root.weatherDescription(root.weatherCode) : ""
    readonly property string tempUnit: root.imperial ? "°F" : "°C"
    readonly property string speedUnit: root.imperial ? "mph" : "km/h"
    readonly property string pressureText: {
        if (!root.available)
            return "\u2014"
        const hpa = root.rawData.current.pressure_msl
        if (root.imperial)
            return (hpa * 0.02953).toFixed(2) + " inHg"
        return Math.round(hpa) + " hPa"
    }
    readonly property string iconGlyph: root.available ? root.weatherGlyph(root.weatherCode, root.isDay) : "\ue049"

    // Hourly forecast: 7 points every 3 hours starting at the current hour.
    readonly property var hourlyPoints: root.buildHourly()

    // Daily forecast: 7 days; left/right are 0..1 positions on the weekly
    // temperature range used by the popup's min/max bars.
    readonly property var dailyDays: root.buildDaily()

    // Normalise the config strings: a leading "+" (e.g. "+45.5") is rejected
    // by Open-Meteo's float parser.
    function coord(value) {
        const n = Number(value)
        return isFinite(n) ? String(n) : "0"
    }

    readonly property string queryUrl: "https://api.open-meteo.com/v1/forecast" + "?latitude=" + root.coord(root.latitude) + "&longitude=" + root.coord(root.longitude) + "&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,pressure_msl,wind_speed_10m,wind_direction_10m,wind_gusts_10m" + "&hourly=temperature_2m,weather_code,precipitation_probability,is_day" + "&daily=weather_code,temperature_2m_max,temperature_2m_min" + "&timezone=auto&forecast_days=7" + "&temperature_unit=" + (root.imperial ? "fahrenheit" : "celsius") + "&wind_speed_unit=" + (root.imperial ? "mph" : "kmh")

    // WMO weather interpretation codes -> short description
    function weatherDescription(code) {
        switch (code) {
        case 0:
            return "Clear sky"
        case 1:
            return "Mainly clear"
        case 2:
            return "Partly cloudy"
        case 3:
            return "Overcast"
        case 45:
        case 48:
            return "Fog"
        case 51:
        case 53:
        case 55:
            return "Drizzle"
        case 56:
        case 57:
            return "Freezing drizzle"
        case 61:
        case 63:
        case 65:
            return "Rain"
        case 66:
        case 67:
            return "Freezing rain"
        case 71:
        case 73:
        case 75:
            return "Snow"
        case 77:
            return "Snow grains"
        case 80:
        case 81:
        case 82:
            return "Rain showers"
        case 85:
        case 86:
            return "Snow showers"
        case 95:
            return "Thunderstorm"
        case 96:
        case 99:
            return "Thunderstorm with hail"
        default:
            return "Unknown"
        }
    }

    // WMO weather code -> icon font glyph (day/night variants where available)
    function weatherGlyph(code, day) {
        switch (code) {
        case 0:
        case 1:
            return day ? "\ue05e" : "\ue051"
        // sunny / moon
        case 2:
            return day ? "\ue053" : "\ue054"
        // partly cloudy
        case 3:
            return "\ue049"
        // cloudy
        case 45:
        case 48:
            return "\ue04c"
        // fog
        case 51:
        case 53:
        case 55:
        case 56:
        case 57:
            return "\ue04a"
        // drizzle
        case 61:
        case 63:
        case 65:
            return "\ue055"
        // rain
        case 66:
        case 67:
            return "\ue058"
        // freezing rain (rain-snow)
        case 71:
        case 73:
        case 75:
        case 77:
            return "\ue059"
        // snow
        case 80:
        case 81:
        case 82:
            return day ? "\ue056" : "\ue057"
        // rain showers
        case 85:
        case 86:
            return day ? "\ue05a" : "\ue05b"
        // snow showers
        case 95:
            return "\ue061"
        // thunderstorm
        case 96:
        case 99:
            return day ? "\ue04d" : "\ue04e"
        // hail
        default:
            return "\ue049"
        // cloudy fallback
        }
    }

    // Short weekday name from a YYYY-MM-DD date (today gets a special label).
    function dayLabel(iso, index) {
        if (index === 0)
            return "Today"
        const parts = iso.split("-")
        const date = new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10))
        return Qt.formatDate(date, "ddd")
    }

    function buildHourly() {
        if (!root.available || root.rawData.hourly === undefined)
            return []
        const h = root.rawData.hourly
        const times = h.time
        if (times === undefined || times.length === 0)
            return []
        const currentHour = String(root.rawData.current.time).slice(0, 13) + ":00"
        let start = times.indexOf(currentHour)
        if (start < 0) {
            start = 0
            while (start < times.length && times[start] < currentHour)
                start++
        }
        if (start >= times.length)
            return []
        const points = []
        for (let i = start; i < times.length && points.length < 7; i += 3) {
            const hour = parseInt(String(times[i]).slice(11, 13), 10)
            const temp = Number(h.temperature_2m[i])
            const precip = h.precipitation_probability !== undefined && h.precipitation_probability[i] !== null ? Number(h.precipitation_probability[i]) : 0
            points.push({
                "label": points.length === 0 ? "Now" : (hour < 10 ? "0" + hour : String(hour)) + ":00",
                "temp": isNaN(temp) ? 0 : temp,
                "glyph": root.weatherGlyph(h.weather_code[i], h.is_day === undefined || h.is_day[i] !== 0),
                "precip": isNaN(precip) ? 0 : Math.round(precip)
            })
        }
        return points
    }

    function buildDaily() {
        if (!root.available || root.rawData.daily === undefined)
            return []
        const d = root.rawData.daily
        const times = d.time
        if (times === undefined || times.length === 0)
            return []
        let lo = Infinity
        let hi = -Infinity
        const rows = []
        for (let i = 0; i < times.length; i++) {
            const min = Math.round(Number(d.temperature_2m_min[i]))
            const max = Math.round(Number(d.temperature_2m_max[i]))
            if (isNaN(min) || isNaN(max))
                continue
            lo = Math.min(lo, min)
            hi = Math.max(hi, max)
            rows.push({
                "label": root.dayLabel(times[i], i),
                "glyph": root.weatherGlyph(d.weather_code[i], true),
                "min": min,
                "max": max
            })
        }
        if (rows.length === 0)
            return []
        const span = Math.max(1, hi - lo)
        for (let i = 0; i < rows.length; i++) {
            rows[i].left = Math.max(0, Math.min(1, (rows[i].min - lo) / span))
            rows[i].right = Math.max(0, Math.min(1, (rows[i].max - lo) / span))
        }
        return rows
    }

    // Refetch only when the cache is stale.
    function refresh() {
        if (root.fetching || !root.stale)
            return
        root.failed = false
        root.fetching = true
        fetch.parsed = false
        fetch.command = ["curl", "-s", "--fail", "--connect-timeout", "5", "--max-time", "15", root.queryUrl]
        fetch.running = true
    }

    function parse(text) {
        if (text === "") {
            root.failed = true
            return false
        }
        try {
            const d = JSON.parse(text)
            if (d === null || typeof d !== "object" || d.current === undefined || d.hourly === undefined || d.daily === undefined) {
                root.failed = true
                return false
            }
            root.rawData = d
            return true
        } catch (e) {
            root.failed = true
            return false
        }
    }

    // Force a refetch on the next refresh() by expiring the cache
    function invalidate() {
        root.lastFetch = 0
    }

    Component.onCompleted: refresh()
    onRefreshIntervalChanged: refreshTimer.interval = root.refreshInterval
    onLatitudeChanged: {
        invalidate()
        root.refresh()
    }
    onLongitudeChanged: {
        invalidate()
        root.refresh()
    }
    onUnitsChanged: {
        invalidate()
        root.refresh()
    }

    Timer {
        id: refreshTimer
        interval: root.refreshInterval
        repeat: true
        running: true
        onTriggered: root.refresh()
    }

    Process {
        id: fetch
        property bool parsed: false
        stdout: StdioCollector {
            onStreamFinished: fetch.parsed = root.parse(text)
        }
        onExited: function (exitCode, exitStatus) {
            root.fetching = false
            if (exitCode !== 0 || !fetch.parsed) {
                root.failed = true
                return
            }
            root.failed = false
            root.lastFetch = Date.now()
        }
    }
}
