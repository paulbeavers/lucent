// The system overview (SystemCard), over the dimmed desktop on the focused
// monitor. mod + A opens it. Escape, mod + A again, or a click outside the card
// closes it.

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: win

    property bool open: false
    signal closeRequested()

    readonly property var monitor: screen ? Hyprland.monitorFor(screen) : null
    readonly property bool focusedHere: !!monitor && !!Hyprland.focusedMonitor
                                        && Hyprland.focusedMonitor.name === monitor.name

    WlrLayershell.namespace: "lucent-system"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    visible: open && focusedHere

    onVisibleChanged: if (visible) keys.forceActiveFocus()

    Rectangle {
        anchors.fill: parent
        color: Theme.alpha("crust", 0.93)

        MouseArea {
            anchors.fill: parent
            onClicked: win.closeRequested()
        }

        // Built only while it shows: there is a window per monitor, and each
        // would redraw itself on every sample.
        Loader {
            anchors.centerIn: parent
            width: Math.min(1500, parent.width * 0.9)
            height: Math.min(900, parent.height * 0.88)
            active: win.visible
            sourceComponent: SystemCard {}
        }
    }

    Item {
        id: keys
        focus: true
        Keys.onEscapePressed: win.closeRequested()
    }
}
