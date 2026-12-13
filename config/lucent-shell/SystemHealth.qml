// What needs attention on this machine, from scripts/health.sh.

import QtQuick
import QtQuick.Layouts

Section {
    title: "Health"
    icon: ""
    accent: !SystemInfo.healthKnown ? Theme.c("subtext")
          : SystemInfo.problems ? Theme.c("yellow") : Theme.c("green")
    figure: !SystemInfo.healthKnown ? ""
          : SystemInfo.problems ? SystemInfo.problems + " to look at" : "All good"

    Repeater {
        model: SystemInfo.health
        delegate: RowLayout {
            id: row
            required property var modelData
            readonly property color tint: modelData.level === "bad" ? Theme.c("red")
                : modelData.level === "warn" ? Theme.c("yellow") : Theme.c("subtext")
            Layout.fillWidth: true
            spacing: 10

            Label {
                text: row.modelData.level === "note" ? "" : ""
                color: row.tint
                font.pixelSize: 13
                Layout.preferredWidth: 18
                Layout.alignment: Qt.AlignTop
                horizontalAlignment: Text.AlignHCenter
            }
            Label {
                text: row.modelData.label
                color: row.tint
                font.pixelSize: 13
                font.bold: true
                Layout.preferredWidth: 66
                Layout.alignment: Qt.AlignTop
            }
            Label {
                text: row.modelData.label === "Updates" && SystemInfo.checkingUpdates
                      ? "checking…" : row.modelData.detail
                font.pixelSize: 13
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }
}
