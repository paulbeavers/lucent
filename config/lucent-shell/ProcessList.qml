// The busiest processes, as top lists them. As many as fit; the rest are clipped.

import QtQuick
import QtQuick.Layouts

Section {
    id: list

    title: "Processes"
    icon: ""
    accent: Theme.c("green")
    figure: SystemInfo.tasks

    // Shared by the header and the rows, so that they line up. The command takes
    // what is left.
    readonly property int userX: 74
    readonly property int cpuX: 180
    readonly property int memX: 350
    readonly property int resX: 424
    readonly property int commandX: 510
    readonly property int meterWidth: 110

    // top's RES is KiB as a bare number, or already scaled ("1.2g").
    function size(res) {
        if (!/^\d+$/.test(res))
            return res.toUpperCase();
        const k = Number(res);
        return k >= 1048576 ? (k / 1048576).toFixed(1) + "G"
             : k >= 1024 ? Math.round(k / 1024) + "M" : k + "K";
    }

    component Heading: Label {
        color: Theme.c("subtext")
        font.pixelSize: 12
        font.bold: true
    }
    component Cell: Label { font.pixelSize: 13 }

    Item {
        Layout.fillWidth: true
        implicitHeight: 18
        Heading { text: "PID" }
        Heading { x: list.userX; text: "USER" }
        Heading { x: list.cpuX; text: "CPU %" }
        Heading { x: list.memX; text: "MEM %" }
        Heading { x: list.resX; text: "RES" }
        Heading { x: list.commandX; text: "COMMAND" }
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 60
        clip: true

        Column {
            width: parent.width
            spacing: 4

            Repeater {
                model: SystemInfo.processes.length
                delegate: Item {
                    id: row
                    required property int index
                    readonly property var process: SystemInfo.processes[index]
                    readonly property real cpu: Number(process["%CPU"])
                    readonly property real mem: Number(process["%MEM"])
                    width: parent.width
                    height: 20

                    Cell { text: row.process.PID; color: Theme.c("subtext") }
                    Cell {
                        x: list.userX
                        width: list.cpuX - list.userX - 10
                        text: row.process.USER
                        color: text === "root" ? Theme.c("red") : Theme.c("blue")
                        elide: Text.ElideRight
                    }
                    Meter {
                        x: list.cpuX
                        anchors.verticalCenter: parent.verticalCenter
                        width: list.meterWidth
                        height: 8
                        value: row.cpu / 100
                        barColor: Theme.c("peach")
                    }
                    Cell {
                        x: list.cpuX + list.meterWidth + 6
                        width: 44
                        horizontalAlignment: Text.AlignRight
                        text: row.cpu.toFixed(1)
                        color: row.cpu >= 1 ? Theme.c("peach") : Theme.c("subtext")
                    }
                    Cell {
                        x: list.memX
                        text: row.mem.toFixed(1)
                        color: row.mem >= 1 ? Theme.c("mauve") : Theme.c("subtext")
                    }
                    Cell { x: list.resX; text: list.size(row.process.RES) }
                    Cell {
                        x: list.commandX
                        width: row.width - list.commandX
                        text: row.process.COMMAND
                        font.bold: row.cpu >= 1
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
