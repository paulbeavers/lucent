// The CPU, memory and network cards, side by side, from Sys's history.

import QtQuick
import QtQuick.Layouts

RowLayout {
    id: graphs

    // Puts the memory amounts under the graph, where there is room for them.
    property bool narrow: false

    function rate(b) {
        if (b >= 1048576) return (b / 1048576).toFixed(1) + " MiB/s";
        if (b >= 1024) return Math.round(b / 1024) + " KiB/s";
        return Math.round(b) + " B/s";
    }

    // The busiest sample in view. The floor keeps an idle link's few packets from
    // filling the graph.
    readonly property real netPeak: Math.max(16384, ...Sys.rxHistory, ...Sys.txHistory)

    spacing: 16

    component HistoryGraph: Graph {
        Layout.fillWidth: true
        Layout.preferredHeight: 110
        Layout.minimumHeight: 80
    }

    Section {
        Layout.fillWidth: true
        Layout.fillHeight: true
        title: "CPU"
        icon: ""
        accent: Theme.c("peach")
        figure: Sys.cpu + "%"
        note: Sys.hasTemp ? Sys.tempC + "°C" : ""
        noteColor: Sys.tempCritical ? Theme.c("red") : Theme.c("yellow")

        HistoryGraph { values: Sys.cpuHistory; lineColor: Theme.c("peach") }

        // Two columns with labels are all that fits across the card; past eight
        // cores those would be too tall, so it is four of meters alone.
        GridLayout {
            id: coreGrid
            readonly property bool labels: Sys.cores.length <= 8
            Layout.fillWidth: true
            columns: labels ? 2 : 4
            columnSpacing: 14
            rowSpacing: 6

            Repeater {
                model: Sys.cores.length
                delegate: RowLayout {
                    id: core
                    required property int index
                    readonly property real load: Sys.cores[index] || 0
                    Layout.fillWidth: true
                    spacing: 8

                    Label {
                        visible: coreGrid.labels
                        text: "C" + core.index
                        color: Theme.c("subtext")
                        font.pixelSize: 12
                        Layout.preferredWidth: 26
                    }
                    Meter {
                        Layout.fillWidth: true
                        value: core.load
                        barColor: Theme.c("peach")
                    }
                    Label {
                        visible: coreGrid.labels
                        text: Math.round(core.load * 100) + "%"
                        font.pixelSize: 12
                        Layout.preferredWidth: 38
                        horizontalAlignment: Text.AlignRight
                    }
                }
            }
        }
    }

    Section {
        id: memoryCard
        readonly property string memory: (Sys.memUsed / 1048576).toFixed(1)
                                          + " / " + SystemInfo.gib(Sys.memTotal * 1024)
        Layout.fillWidth: true
        Layout.fillHeight: true
        title: "Memory"
        icon: ""
        accent: Theme.c("mauve")
        figure: graphs.narrow ? Sys.memPercent + "%" : memory

        HistoryGraph { values: Sys.memHistory; lineColor: Theme.c("mauve") }

        Label {
            visible: graphs.narrow
            text: memoryCard.memory
            color: Theme.c("mauve")
            font.pixelSize: 12
            font.bold: true
        }
        RowLayout {
            Layout.fillWidth: true
            visible: Sys.swapTotal > 0
            spacing: 8
            Label { text: "Swap"; color: Theme.c("subtext"); font.pixelSize: 12; Layout.preferredWidth: 40 }
            Meter {
                Layout.fillWidth: true
                value: Sys.swapTotal > 0 ? Sys.swapUsed / Sys.swapTotal : 0
                barColor: Theme.c("mauve")
            }
            Label {
                text: SystemInfo.gib(Sys.swapUsed * 1024) + " / " + SystemInfo.gib(Sys.swapTotal * 1024)
                font.pixelSize: 12
            }
        }
    }

    Section {
        Layout.fillWidth: true
        Layout.fillHeight: true
        title: "Network"
        icon: ""
        accent: Theme.c("sapphire")

        HistoryGraph {
            values: Sys.rxHistory
            lineColor: Theme.c("sapphire")
            values2: Sys.txHistory
            lineColor2: Theme.c("pink")
            peak: graphs.netPeak

            Label {
                anchors { top: parent.top; left: parent.left }
                text: graphs.rate(graphs.netPeak)
                color: Theme.c("subtext")
                font.pixelSize: 11
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 14
            Label { text: "↓ " + graphs.rate(Sys.rxRate); color: Theme.c("sapphire"); font.pixelSize: 12; font.bold: true }
            Label { text: "↑ " + graphs.rate(Sys.txRate); color: Theme.c("pink"); font.pixelSize: 12; font.bold: true }
            Item { Layout.fillWidth: true }
        }
    }
}
