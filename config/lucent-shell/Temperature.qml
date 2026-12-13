// The CPU's sensor (see scripts/stats.sh); gone if there is none. Just the
// figure: the °C says what it is. Red from 82°C.

import QtQuick

Pill {
    text: Sys.hasTemp ? Sys.tempC + "°C" : ""
    fg: Sys.tempCritical ? Theme.c("red") : Theme.c("yellow")
    onClicked: Settings.systemOpen = !Settings.systemOpen
}
