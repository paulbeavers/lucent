// The system overview's content: the machine's facts and health on the left, and
// live graphs, the busiest processes and the disks on the right.

import QtQuick
import QtQuick.Layouts

Rectangle {
    id: card

    radius: 18
    color: Theme.c("base")
    border.width: 2
    border.color: Theme.c("surface0")

    // Clicks on the card stay on it.
    MouseArea { anchors.fill: parent }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 26
        spacing: 26

        ColumnLayout {
            Layout.preferredWidth: card.width * 0.36
            Layout.maximumWidth: card.width * 0.36
            Layout.fillHeight: true
            spacing: 6

            SystemFacts {
                Layout.fillWidth: true
                Layout.fillHeight: true
                // A 13" MacBook's screen at scale 2 has no room for every fact.
                compact: card.height < 800
            }
            SystemHealth {
                Layout.fillWidth: true
                Layout.topMargin: 8
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 16

            SystemGraphs {
                Layout.fillWidth: true
                // The sections in it fill the row, which would otherwise claim
                // height from the process list.
                Layout.fillHeight: false
                // Either MacBook at scale 2: the amounts do not fit beside the
                // Memory card's title.
                narrow: card.width < 1400
            }
            ProcessList {
                Layout.fillWidth: true
                Layout.fillHeight: true
            }
            Section {
                Layout.fillWidth: true
                title: "Disks"
                icon: ""
                accent: Theme.c("teal")

                Repeater {
                    model: SystemInfo.disks
                    delegate: ColumnLayout {
                        id: disk
                        required property var modelData
                        readonly property real total: modelData.bytes.total
                        readonly property real used: total - modelData.bytes.free
                        Layout.fillWidth: true
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            Label { text: disk.modelData.mountpoint; font.pixelSize: 14; font.bold: true }
                            Label { text: disk.modelData.filesystem; color: Theme.c("subtext"); font.pixelSize: 12 }
                            Item { Layout.fillWidth: true }
                            Label {
                                text: SystemInfo.gib(disk.used) + " / " + SystemInfo.gib(disk.total)
                                      + "   " + Math.round(100 * disk.used / disk.total) + "%"
                                color: Theme.c("teal")
                                font.pixelSize: 13
                            }
                        }
                        Meter {
                            Layout.fillWidth: true
                            value: disk.used / disk.total
                            barColor: value > 0.9 ? Theme.c("red") : Theme.c("teal")
                        }
                    }
                }
            }
        }
    }
}
