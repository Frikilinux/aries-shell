pragma ComponentBehavior: Bound

import QtQuick
import "../theme"

// Diverging traffic chart: download above the baseline (accent), upload
// below (muted). The vertical scale is symmetric and auto-fits the visible
// window; horizontal grid labels use binary units.
Item {
    id: graph

    property var samples: []
    property color downloadColor: Theme.offPeakColor
    property color labelColor: Theme.fgColorMuted
    property int chartHeight: 92

    readonly property var latest: graph.samples.length > 0 ? graph.samples[graph.samples.length - 1] : null
    readonly property real latestDown: graph.latest ? graph.latest.down : 0
    readonly property real latestUp: graph.latest ? graph.latest.up : 0
    readonly property string downRate: NetworkTraffic.formatRate(graph.latestDown)
    readonly property string upRate: NetworkTraffic.formatRate(graph.latestUp)
    readonly property string downValue: graph.downRate.slice(0, graph.downRate.lastIndexOf(" "))
    readonly property string downUnit: graph.downRate.slice(graph.downRate.lastIndexOf(" ") + 1)
    readonly property string upValue: graph.upRate.slice(0, graph.upRate.lastIndexOf(" "))
    readonly property string upUnit: graph.upRate.slice(graph.upRate.lastIndexOf(" ") + 1)

    // Fixed field widths measured from the widest possible rate; each metric
    // occupies the same box, so only digits inside the number field change.
    readonly property real arrowWidth: Math.ceil(arrowSample.implicitWidth)
    readonly property real numberWidth: Math.ceil(numberSample.implicitWidth)
    readonly property real unitWidth: Math.ceil(unitSample.implicitWidth)

    implicitHeight: headerRow.height + 4 + graph.chartHeight

    onDownloadColorChanged: canvas.requestPaint()
    onLabelColorChanged: canvas.requestPaint()

    Text {
        id: arrowSample
        visible: false
        text: "↓"
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 5
        font.features: ({
                "tnum": 1
            })
    }

    Text {
        id: numberSample
        visible: false
        text: "1023"
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 5
        font.features: ({
                "tnum": 1
            })
    }

    Text {
        id: unitSample
        visible: false
        text: "MiB/s"
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 5
        font.features: ({
                "tnum": 1
            })
    }

    Item {
        id: headerRow
        width: parent.width
        height: Math.max(headerTitle.implicitHeight, legend.implicitHeight)

        Text {
            id: headerTitle
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "TRAFFIC"
            color: Theme.fgColorMuted
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 5
            font.letterSpacing: 1.5
        }

        Row {
            id: legend
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            // Gap between the two fixed-width metric groups.
            spacing: 6

            Row {
                spacing: 3

                Text {
                    width: graph.arrowWidth
                    text: "↓"
                    color: Theme.accentColor
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 5
                    font.features: ({
                            "tnum": 1
                        })
                }

                Text {
                    width: graph.numberWidth
                    horizontalAlignment: Text.AlignRight
                    text: graph.downValue
                    color: Theme.accentColor
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 5
                    font.features: ({
                            "tnum": 1
                        })
                }

                Text {
                    width: graph.unitWidth
                    horizontalAlignment: Text.AlignRight
                    text: graph.downUnit
                    color: Theme.accentColor
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 5
                    font.features: ({
                            "tnum": 1
                        })
                }
            }

            Row {
                spacing: 3

                Text {
                    width: graph.arrowWidth
                    text: "↑"
                    color: Theme.fgColor
                    opacity: 0.55
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 5
                    font.features: ({
                            "tnum": 1
                        })
                }

                Text {
                    width: graph.numberWidth
                    horizontalAlignment: Text.AlignRight
                    text: graph.upValue
                    color: Theme.fgColor
                    opacity: 0.55
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 5
                    font.features: ({
                            "tnum": 1
                        })
                }

                Text {
                    width: graph.unitWidth
                    horizontalAlignment: Text.AlignRight
                    text: graph.upUnit
                    color: Theme.fgColor
                    opacity: 0.55
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 5
                    font.features: ({
                            "tnum": 1
                        })
                }
            }
        }
    }

    Rectangle {
        id: panel
        anchors.top: headerRow.bottom
        anchors.topMargin: 4
        width: parent.width
        height: graph.chartHeight
        radius: 4
        // color: Qt.rgba(0, 0, 0, 0.18)
        color: Theme.bgColor
        border.width: 1
        border.color: Theme.borderColorRest

        Canvas {
            id: canvas
            property var samples: graph.samples
            onSamplesChanged: canvas.requestPaint()
            onWidthChanged: canvas.requestPaint()
            onHeightChanged: canvas.requestPaint()
            Component.onCompleted: canvas.requestPaint()

            anchors.fill: parent
            anchors.margins: 1

            function css(c, a) {
                return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + a + ")"
            }

            onPaint: {
                const ctx = getContext("2d")
                const w = width
                const h = height
                ctx.clearRect(0, 0, w, h)
                if (w <= 0 || h <= 0)
                    return
                const s = canvas.samples
                const padX = 0
                const padY = 8
                let peak = 0
                for (let i = 0; i < s.length; i++) {
                    if (s[i].down > peak)
                        peak = s[i].down
                    if (s[i].up > peak)
                        peak = s[i].up
                }

                const maxScale = NetworkTraffic.niceScale(peak)
                const topLabel = NetworkTraffic.formatRate(maxScale)
                const midLabel = NetworkTraffic.formatRate(maxScale / 2)
                const fontSize = Math.max(9, Theme.fontSize - 6)
                // Quote the family: unquoted multi-word names fail in Context2D.
                ctx.font = fontSize + "px \"" + Theme.fontFamily + "\""
                const plotW = Math.max(20, w - padX * 2)
                const plotH = h - padY * 2
                if (plotH <= 0)
                    return
                const cy = padY + plotH / 2
                const half = plotH / 2
                const left = padX
                const right = padX + plotW
                const base = Math.round(cy)

                // Grid: +max, +half, 0, -half, -max.
                ctx.lineWidth = 1
                for (let g = -2; g <= 2; g++) {
                    const y = Math.round(cy - half * g / 2) + 0.5
                    ctx.strokeStyle = g === 0 ? canvas.css(Theme.fgColor, 0.22) : canvas.css(Theme.fgColor, 0.12)
                    ctx.beginPath()
                    ctx.moveTo(left, y)
                    ctx.lineTo(right, y)
                    ctx.stroke()
                }

                const limit = NetworkTraffic.historyLimit
                const slot = plotW / limit
                const barW = Math.max(1, Math.floor(slot * 0.7))
                const startSlot = limit - s.length
                for (let i = 0; i < s.length; i++) {
                    const x = Math.round(left + (startSlot + i) * slot + (slot - barW) / 2)
                    const downH = Math.round(Math.min(1, Math.max(0, s[i].down / maxScale)) * half)
                    const upH = Math.round(Math.min(1, Math.max(0, s[i].up / maxScale)) * half)
                    if (downH > 0) {
                        ctx.fillStyle = canvas.css(graph.downloadColor, 0.9)
                        ctx.fillRect(x, base - Math.max(1, downH), barW, Math.max(1, downH))
                    }
                    if (upH > 0) {
                        ctx.fillStyle = canvas.css(Theme.fgColor, 0.4)
                        ctx.fillRect(x, base, barW, Math.max(1, upH))
                    }
                }

                // Baseline on top of the bars.
                ctx.strokeStyle = canvas.css(Theme.fgColor, 0.22)
                ctx.beginPath()
                ctx.moveTo(left, Math.round(cy) + 0.5)
                ctx.lineTo(right, Math.round(cy) + 0.5)
                ctx.stroke()

                // Scale labels float over the bars, left-aligned on the upper
                // half's max and half lines, with a translucent backing pill.
                ctx.textAlign = "left"
                ctx.textBaseline = "middle"
                const labelLeft = padX
                const pillH = fontSize + 5
                const drawLabel = function (text, y) {
                    const pillW = Math.ceil(ctx.measureText(text).width) + 8
                    const pillY = Math.round(y - pillH / 2)
                    // ctx.fillStyle = "rgba(0,0,0,0.5)"
                    ctx.fillStyle = canvas.css(Theme.bgColor, 0.70)
                    ctx.fillRect(labelLeft, pillY, pillW, pillH)
                    ctx.fillStyle = canvas.css(graph.labelColor, 0.85)
                    ctx.fillText(text, labelLeft + 4, y)
                }
                drawLabel(topLabel, Math.round(cy - half) + 0.5)
                drawLabel(midLabel, Math.round(cy - half / 2) + 0.5)
            }
        }
    }
}
