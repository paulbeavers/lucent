import QtQuick

Pill {
    icon: "\uf4bc"
    text: Sys.cpu + "%"
    fg: Theme.c("peach")
    onClicked: Settings.systemOpen = !Settings.systemOpen
}
