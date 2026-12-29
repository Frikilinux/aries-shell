pragma ComponentBehavior: Bound
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Per-interface network throughput history shared by the popup charts.
//
// Samples /proc/net/dev once a second (cumulative RX/TX byte counters) and
// keeps the last `historyLimit` rates per wired/Wi-Fi interface, oldest first.
// Sampling runs continuously while network devices exist so the graph is
// already populated when the popup opens. Counter resets/negative deltas are
// treated as zero traffic instead of producing spikes.
Singleton {
    id: root

    readonly property int historyLimit: 60
    readonly property int sampleMs: 1000

    // iface -> [{ down, up }, ...] in bytes/s
    property var histories: ({})
    // iface -> { rx, tx } last cumulative counters
    property var prev: ({})
    property real lastSampleAt: 0

    function historyFor(name) {
        const h = root.histories[name]
        return h === undefined ? [] : h
    }

    function clear() {
        root.histories = ({})
        root.prev = ({})
        root.lastSampleAt = 0
    }

    function poll() {
        if (!sample.running)
            sample.running = true
    }

    function handleOutput(text) {
        const now = Date.now()
        const last = root.lastSampleAt
        const dt = last > 0 ? (now - last) / 1000 : 0
        const prev = root.prev

        // Only keep interfaces exposed by NetworkDevices (wired + Wi-Fi).
        const wanted = {}
        for (let i = 0; i < NetworkDevices.ordered.length; i++)
            wanted[NetworkDevices.ordered[i].name] = true

        const parsed = {}
        const lines = String(text).split("\n")
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i]
            const colon = line.indexOf(":")
            if (colon < 0)
                continue
            const name = line.slice(0, colon).trim()
            if (!wanted[name])
                continue
            const cols = line.slice(colon + 1).trim().split(/\s+/)
            if (cols.length < 9)
                continue
            const rx = parseFloat(cols[0])
            const tx = parseFloat(cols[8])
            if (!isFinite(rx) || !isFinite(tx))
                continue
            parsed[name] = {
                rx: rx,
                tx: tx
            }
        }

        const nextPrev = {}
        const nextHist = {}
        for (const name in parsed) {
            const cur = parsed[name]
            const p = prev[name]
            let down = 0
            let up = 0
            if (p !== undefined && dt > 0) {
                const dr = cur.rx - p.rx
                const du = cur.tx - p.tx
                if (dr >= 0)
                    down = dr / dt
                if (du >= 0)
                    up = du / dt
            }
            nextPrev[name] = {
                rx: cur.rx,
                tx: cur.tx
            }

            const old = root.histories[name]
            let h = old === undefined ? [] : old.slice()
            if (dt > 0) {
                h.push({
                    down: down,
                    up: up
                })
                if (h.length > root.historyLimit)
                    h = h.slice(h.length - root.historyLimit)
            }
            nextHist[name] = h
        }

        root.histories = nextHist
        root.prev = nextPrev
        root.lastSampleAt = now
    }

    // "1.23 MiB/s" / "400 MiB/s" / "0 B/s"
    function formatRate(bytesPerSec) {
        if (!(bytesPerSec > 0))
            return "0 B/s"
        const units = ["B/s", "KiB/s", "MiB/s", "GiB/s"]
        let v = bytesPerSec
        let i = 0
        while (v >= 1024 && i < units.length - 1) {
            v /= 1024
            i++
        }
        let s
        if (v >= 100)
            s = v.toFixed(0)
        else if (v >= 10)
            s = v.toFixed(1)
        else
            s = v.toFixed(2)
        if (s.indexOf(".") >= 0)
            s = s.replace(/0+$/, "").replace(/\.$/, "")
        return s + " " + units[i]
    }

    // Smallest readable binary ceiling >= value (1/2/4/5/8 ladder per unit).
    function niceScale(value) {
        if (!(value > 0))
            return 1024
        const units = [1, 1024, 1048576, 1073741824, 1099511627776]
        const steps = [1, 2, 4, 5, 8, 10, 20, 40, 50, 80, 100, 200, 400, 500, 800, 1000]
        let unit = 0
        while (unit < units.length - 1 && value >= units[unit + 1])
            unit++
        while (true) {
            const x = value / units[unit]
            for (let i = 0; i < steps.length; i++) {
                if (steps[i] >= x)
                    return steps[i] * units[unit]
            }
            if (unit < units.length - 1) {
                unit++
            } else {
                return 1000 * units[unit]
            }
        }
    }

    Component.onCompleted: if (NetworkDevices.ordered.length > 0)
        root.poll()

    Timer {
        interval: root.sampleMs
        repeat: true
        running: NetworkDevices.ordered.length > 0
        onTriggered: root.poll()
        onRunningChanged: {
            if (running)
                root.poll()
            else
                root.clear()
        }
    }

    Process {
        id: sample
        command: ["/bin/cat", "/proc/net/dev"]
        stdout: StdioCollector {
            onStreamFinished: root.handleOutput(text)
        }
    }
}
