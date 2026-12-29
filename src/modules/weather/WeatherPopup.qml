pragma ComponentBehavior: Bound

import QtQuick
import "../theme"
import "../icon"
import "../popup"

// Current conditions, four key metrics, an hourly curve card and a 7-day
// min/max list, all fed by WeatherService (Open-Meteo).
BarPopup {
    id: popup

    popupWidth: 400
    // Tall enough for the full weather content (no vertical scroll)
    maxContentHeight: popup.screen ? Math.min(720, Math.round(popup.screen.height) - 96) : 720

    // One label/value cell in the metrics row (natural width; the label sits
    // flush left above its value)
    component Metric: Column {
        id: metric

        required property string label
        required property string value

        spacing: 1

        Text {
            text: metric.label
            color: Theme.fgColorMuted
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 5
        }

        Text {
            text: metric.value
            color: Theme.fgColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 1
            font.features: ({
                    "tnum": 1
                })
        }
    }

    function popupOpened() {
        WeatherService.refresh()
    }

    // Header: title + refresh + close
    Item {
        width: parent.width
        height: 26

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "Weather"
            color: Theme.fgColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            font.bold: true
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12

            Icon {
                glyph: "\ue01a" // arrow-clockwise (refresh)
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: WeatherService.refresh()
                }
            }

            Icon {
                glyph: "\ue02f" // dismiss
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: popup.visible = false
                }
            }
        }
    }

    // Current conditions: big icon + temperature + description / feels like,
    // left-aligned as one group.
    Item {
        id: currentRow
        width: parent.width
        height: 72

        Item {
            id: currentGroup
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: bigIcon.implicitWidth + 18 + tempText.implicitWidth + 20 + conditionCol.implicitWidth
            height: Math.max(bigIcon.implicitHeight, tempText.implicitHeight, conditionCol.implicitHeight)

            Icon {
                id: bigIcon
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                glyph: WeatherService.available ? WeatherService.iconGlyph : "\ue049"
                color: Theme.fgColor
                font.pixelSize: Math.round(Theme.iconSize * 3)
                opacity: WeatherService.available ? 1 : 0.4
            }

            Text {
                id: tempText
                anchors.left: bigIcon.right
                anchors.leftMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                text: WeatherService.available ? WeatherService.temp + "°" : "\u2014"
                color: Theme.fgColor
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize + 26
                font.bold: true
                font.features: ({
                        "tnum": 1
                    })
            }

            Column {
                id: conditionCol
                anchors.left: tempText.right
                anchors.leftMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Text {
                    text: WeatherService.available ? WeatherService.description : WeatherService.failed ? "Weather unavailable" : "Fetching weather\u2026"
                    color: Theme.fgColor
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.bold: true
                }

                Text {
                    text: WeatherService.available ? "Feels like " + WeatherService.feelsLike + "°" : ""
                    color: Theme.fgColorMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 3
                    font.features: ({
                            "tnum": 1
                        })
                }
            }
        }
    }

    // Four key metrics justified edge to edge (first flush left, last flush
    // right, equal proportional gaps between their natural widths).
    Row {
        id: metricsRow
        width: parent.width
        spacing: Math.max(8, (metricsRow.width - humidityMetric.implicitWidth - windMetric.implicitWidth - gustsMetric.implicitWidth - pressureMetric.implicitWidth) / 3)

        Metric {
            id: humidityMetric
            label: "Humidity"
            value: WeatherService.available ? WeatherService.humidity + " %" : "\u2014"
        }

        Metric {
            id: windMetric
            label: "Wind"
            value: WeatherService.available ? Math.round(WeatherService.windSpeed) + " " + WeatherService.speedUnit : "\u2014"
        }

        Metric {
            id: gustsMetric
            label: "Gusts"
            value: WeatherService.available ? Math.round(WeatherService.windGust) + " " + WeatherService.speedUnit : "\u2014"
        }

        Metric {
            id: pressureMetric
            label: "Pressure"
            value: WeatherService.pressureText
        }
    }

    // Hourly forecast card: temperature curve + icons, precipitation, time
    Rectangle {
        id: hourlyCard
        visible: WeatherService.hourlyPoints.length > 0
        width: parent.width
        height: visible ? 152 : 0
        radius: 6
        color: Qt.alpha(Theme.fgColor, 0.05)

        readonly property var points: WeatherService.hourlyPoints
        readonly property int pad: 10
        readonly property real colW: (width - pad * 2) / Math.max(1, points.length)
        readonly property int graphTop: 32
        readonly property int graphHeight: 42

        Canvas {
            id: hourlyCanvas
            x: hourlyCard.pad
            y: hourlyCard.graphTop
            width: hourlyCard.width - hourlyCard.pad * 2
            height: hourlyCard.graphHeight

            property var points: hourlyCard.points
            onPointsChanged: hourlyCanvas.requestPaint()
            onWidthChanged: hourlyCanvas.requestPaint()
            onHeightChanged: hourlyCanvas.requestPaint()
            Component.onCompleted: hourlyCanvas.requestPaint()

            function css(c, a) {
                return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + a + ")"
            }

            onPaint: {
                const ctx = getContext("2d")
                const w = hourlyCanvas.width
                const h = hourlyCanvas.height
                ctx.clearRect(0, 0, w, h)
                const pts = hourlyCanvas.points
                if (pts === null || pts === undefined || pts.length === 0 || w <= 0 || h <= 0)
                    return
                let lo = Infinity
                let hi = -Infinity
                for (let i = 0; i < pts.length; i++) {
                    const t = Number(pts[i].temp)
                    if (!isFinite(t))
                        continue
                    lo = Math.min(lo, t)
                    hi = Math.max(hi, t)
                }
                if (!isFinite(lo))
                    return
                const span = Math.max(1, hi - lo)
                const topPad = 5
                const botPad = 6
                const yOf = v => topPad + (1 - (v - lo) / span) * (h - topPad - botPad)
                const xOf = i => (i + 0.5) * (w / pts.length)
                const trace = function () {
                    ctx.beginPath()
                    ctx.moveTo(xOf(0), yOf(Number(pts[0].temp)))
                    for (let i = 0; i < pts.length - 1; i++) {
                        const x0 = xOf(i)
                        const y0 = yOf(Number(pts[i].temp))
                        const x1 = xOf(i + 1)
                        const y1 = yOf(Number(pts[i + 1].temp))
                        ctx.quadraticCurveTo(x0, y0, (x0 + x1) / 2, (y0 + y1) / 2)
                    }
                    const last = pts.length - 1
                    ctx.lineTo(xOf(last), yOf(Number(pts[last].temp)))
                }

                if (pts.length > 1) {
                    trace()
                    ctx.lineTo(xOf(pts.length - 1), h)
                    ctx.lineTo(xOf(0), h)
                    ctx.closePath()
                    ctx.fillStyle = css(Theme.accentColor, 0.14)
                    ctx.fill()
                }

                trace()
                ctx.strokeStyle = css(Theme.accentColor, 0.95)
                ctx.lineWidth = 1.5
                ctx.lineJoin = "round"
                ctx.lineCap = "round"
                ctx.stroke()

                for (let i = 0; i < pts.length; i++) {
                    ctx.beginPath()
                    ctx.arc(xOf(i), yOf(Number(pts[i].temp)), 2.5, 0, Math.PI * 2)
                    ctx.fillStyle = css(Theme.accentColor, 1)
                    ctx.fill()
                }
            }
        }

        Repeater {
            model: hourlyCard.points

            delegate: Item {
                required property var modelData
                required property int index

                x: hourlyCard.pad + index * hourlyCard.colW
                y: 0
                width: hourlyCard.colW
                height: hourlyCard.height

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 8
                    text: Math.round(parent.modelData.temp) + "°"
                    color: Theme.fgColor
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 1
                    font.features: ({
                            "tnum": 1
                        })
                }

                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: hourlyCard.graphTop + hourlyCard.graphHeight + 5
                    glyph: parent.modelData.glyph
                    color: Theme.fgColorMuted
                    font.pixelSize: Math.round(Theme.iconSize * 1.3)
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: hourlyCard.graphTop + hourlyCard.graphHeight + 32
                    text: parent.modelData.precip + " %"
                    color: Theme.fgColorMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 4
                    font.features: ({
                            "tnum": 1
                        })
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: hourlyCard.graphTop + hourlyCard.graphHeight + 52
                    text: parent.modelData.label
                    color: Theme.fgColorMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 5
                    font.features: ({
                            "tnum": 1
                        })
                }
            }
        }
    }

    // 7-day forecast group: day, icon, min, range bar, max
    Rectangle {
        id: dailyGroup
        visible: WeatherService.dailyDays.length > 0
        width: parent.width
        height: visible ? dailyColumn.implicitHeight : 0
        radius: 6
        color: Qt.alpha(Theme.fgColor, 0.05)

        Column {
            id: dailyColumn
            width: parent.width

            Repeater {
                model: WeatherService.dailyDays

                delegate: Item {
                    id: dayRow
                    required property var modelData
                    required property int index

                    readonly property bool last: index === WeatherService.dailyDays.length - 1

                    width: dailyColumn.width
                    height: 36

                    Text {
                        id: dayText
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 50
                        text: dayRow.modelData.label
                        color: Theme.fgColor
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 2
                        elide: Text.ElideRight
                    }

                    Icon {
                        id: dayIcon
                        anchors.left: dayText.right
                        anchors.leftMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 26
                        horizontalAlignment: Text.AlignHCenter
                        glyph: dayRow.modelData.glyph
                        color: Theme.fgColorMuted
                        font.pixelSize: Theme.fontSize + 4
                    }

                    Text {
                        id: lowText
                        anchors.left: dayIcon.right
                        anchors.leftMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: 30
                        horizontalAlignment: Text.AlignRight
                        text: dayRow.modelData.min + "°"
                        color: Theme.fgColorMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 2
                        font.features: ({
                                "tnum": 1
                            })
                    }

                    Text {
                        id: highText
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 30
                        horizontalAlignment: Text.AlignRight
                        text: dayRow.modelData.max + "°"
                        color: Theme.fgColor
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 2
                        font.features: ({
                                "tnum": 1
                            })
                    }

                    Item {
                        id: rangeTrack
                        anchors.left: lowText.right
                        anchors.leftMargin: 8
                        anchors.right: highText.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        height: 4

                        Rectangle {
                            anchors.fill: parent
                            radius: 2
                            color: Qt.rgba(Theme.fgColor.r, Theme.fgColor.g, Theme.fgColor.b, 0.16)
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.round(rangeTrack.width * dayRow.modelData.left)
                            width: Math.max(2, Math.round(rangeTrack.width * (dayRow.modelData.right - dayRow.modelData.left)))
                            height: parent.height
                            radius: 2
                            color: Theme.accentColor
                        }
                    }

                    Rectangle {
                        visible: !dayRow.last
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: Qt.alpha(Theme.bgBarColor, 0.85)
                    }
                }
            }
        }
    }
}
