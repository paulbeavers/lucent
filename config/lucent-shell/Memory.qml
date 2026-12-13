import QtQuick

Pill {
    icon: "\uefc5"
    text: Sys.memPercent + "%"
    fg: Theme.c("mauve")
    tip: (Sys.memUsed / 1048576).toFixed(1) + "G / " + (Sys.memTotal / 1048576).toFixed(1) + "G"
    onClicked: Settings.systemOpen = !Settings.systemOpen
}
