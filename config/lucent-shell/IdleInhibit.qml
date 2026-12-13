// Keep the screen awake. This is only the switch, forgotten when the shell
// restarts: IdleInhibitor needs a surface, so it is on each bar window.

import QtQuick

Pill {
    text: Settings.idleInhibited ? "\u{f0176}" : "\u{f06ca}"
    fg: Settings.idleInhibited ? Theme.c("peach") : Theme.c("subtext")
    tip: Settings.idleInhibited ? "Idle inhibited — screen will not lock" : "Idle normal"
    onClicked: Settings.idleInhibited = !Settings.idleInhibited
}
