import QtQuick
import QtQuick.Layouts

ColumnLayout {
    property var samples: gamePage.record.samples || []
    property var metrics: ["gpuTempMax", "cpuTempMax", "gpuLoadAvg", "gpuPowerMax", "vramMax", "ramMax", "cpuLoadAvg"]
    property int metric: 0
    id: chart
    property var points: samples.slice(0, 20).reverse().filter((s) => {
        return typeof s[metrics[metric]] === "number";
    })
    property var values: points.map((s) => {
        return s[metrics[metric]];
    })
    property real peak: values.reduce((high, value) => Math.max(high, value), 1)

    Layout.fillWidth: true

    Flow {
        Layout.fillWidth: true
        spacing: 5

        Repeater {
            model: ["GPU °C", "CPU °C", "GPU %", "GPU W", "VRAM MiB", "RAM MiB", "CPU %"]

            delegate: Chip {
                required property int index
                required property string modelData

                label: modelData
                active: metric === index
                onClicked: metric = index
            }

        }

        Chip {
            label: "Benchmark A/B ↗"
            tint: pal.violet
            active: true
            onClicked: win.gameView = "bench"
        }

        Chip {
            label: hub.tr("Historial ↗", "History ↗")
            onClicked: win.studio(5)
        }

    }

    Rectangle {
        Layout.fillWidth: true
        id: plot
        implicitHeight: Math.max(140, Math.min(280, gamePage.height - 1000))
        radius: 12
        color: pal.card
        border.color: pal.border

        Text {
            anchors.centerIn: parent
            visible: values.length === 0
            color: pal.dim
            text: hub.tr("Sin muestras registradas", "No recorded samples")
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 6

            Repeater {
                model: values

                delegate: ColumnLayout {
                    required property real modelData
                    required property int index
                    readonly property var point: chart.points[index] || ({})
                    HoverHandler { id: hover }
                    Tip {
                        visible: hover.hovered
                        text: modelData + "  ·  " + hub.stamp(parent.point.start) + "  ·  " + win.durationText(parent.point.duration || 0)
                    }

                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Item {
                        Layout.fillHeight: true
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        color: pal.text
                        font.pixelSize: 11
                        text: modelData
                        visible: chart.width / chart.values.length > implicitWidth + 10
                    }

                    Rectangle {
                        Layout.preferredHeight: Math.max(2, modelData / chart.peak * (plot.height - 73))
                        Layout.fillWidth: true
                        radius: 4

                        gradient: Gradient {
                            GradientStop {
                                position: 0
                                color: pal.accent
                            }

                            GradientStop {
                                position: 1
                                color: "#224658"
                            }

                        }

                    }

                }

            }

        }

    }

    Text {
        color: pal.dim
        font.pixelSize: 12
        text: hub.tr("Sesiones de más antigua a más reciente  ·  ", "Sessions from oldest to newest  ·  ") + values.length
    }

    Text {
        visible: !hub.stats.length
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: pal.dim
        text: hub.tr("Usa Medir sesión en el menú Jugar para registrar FPS y tiempos de fotograma.", "Use Record session in the Play menu to collect FPS and frame times.")
    }

    Repeater {
        model: hub.stats.slice(0, 10)

        delegate: RowLayout {
            required property var modelData

            Layout.fillWidth: true

            Text {
                text: hub.stamp(modelData.at)
                color: pal.dim
                font.pixelSize: 12
            }

            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: modelData.label + "  " + (modelData.proton || "")
                color: pal.text
            }

            Pill {
                label: (modelData.avgFps || "—") + " FPS"
            }

            Pill {
                label: "1%  " + (modelData.low1 || "—")
                tint: pal.violet
            }

            Pill {
                label: "P99  " + (modelData.p99ms || "—") + " ms"
                tint: pal.sky
            }

        }

    }

}
