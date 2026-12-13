pragma Singleton

// The dock's settings: marker files in ~/.config/lucent that dock.sh writes
// and lucent-config's Dock page reads back. Mode, position, scope and
// auto-hide are read once: dock.sh restarts the shell when any changes. Whether the dock is hidden
// comes from bar.sh at start (LUCENT_DOCK_HIDDEN) and from dock.sh over IPC
// afterwards, because a file's absence cannot be watched.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: settings

    // Dock style unless the file says "panel"; bottom unless it says "top", so
    // a missing or unreadable file means the default: the floating dock, with
    // the bar along the top. lucent-config's Dock page reads it the same way.
    readonly property bool panelMode: modeFile.text().trim() === "panel"
    readonly property string edge: positionFile.text().trim() === "top" ? "top" : "bottom"

    // Which apps the dock shows: every running one, or (dock-scope says
    // "workspace") only those with a window on the workspace in front of you.
    // Pinned apps and minimized windows show either way.
    readonly property bool scopeWorkspace: scopeFile.text().trim() === "workspace"
    // dock-autohide says "on": whatever holds the dock (the floating dock, or
    // the whole panel) slides off the edge, gives windows its space, and
    // comes back when the pointer reaches that edge.
    readonly property bool autohide: autohideFile.text().trim() === "on"

    // In dock style the bar is at the top whatever the dock's edge.
    readonly property bool barAtTop: !panelMode || edge === "top"

    property bool dockHidden: Quickshell.env("LUCENT_DOCK_HIDDEN") === "1"
    property bool idleInhibited: false
    // The system overview (SystemWindow): mod + A, and a click on the bar's
    // CPU, memory or temperature.
    property bool systemOpen: false

    // The top bar's islands and the panel strip. 58 holds the dock's 48px
    // buttons with 5px to spare either side (DockRow).
    readonly property int barHeight: 38
    readonly property int panelHeight: 58
    // The room a pill gets: the bar's height less its margins — 4px either
    // side inside the top bar's islands (themselves barHeight - 6), 12px
    // either side in the panel.
    readonly property int pillHeight: panelMode ? panelHeight - 24 : barHeight - 6 - 8

    FileView {
        id: modeFile
        path: Theme.config + "/lucent/dock-mode"
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: scopeFile
        path: Theme.config + "/lucent/dock-scope"
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: autohideFile
        path: Theme.config + "/lucent/dock-autohide"
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: positionFile
        path: Theme.config + "/lucent/dock-position"
        blockLoading: true
        printErrors: false
    }
}
