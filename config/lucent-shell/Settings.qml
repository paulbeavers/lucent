pragma Singleton

// The dock's settings: files in ~/.config/lucent that dock.sh writes, and
// lucent-config's Dock page reads. They are read once, and dock.sh restarts the
// shell when one changes. Whether the dock is hidden comes from bar.sh at start
// (LUCENT_DOCK_HIDDEN) and then from dock.sh over IPC, because a file's absence
// cannot be watched.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: settings

    // A missing file means the default, which lucent-config's Dock page has to
    // agree with: dock style, at the bottom.
    readonly property bool panelMode: modeFile.text().trim() === "panel"
    readonly property string edge: positionFile.text().trim() === "top" ? "top" : "bottom"

    // Only the apps with a window on the workspace in front of you, as well as
    // the pinned ones and any minimized window.
    readonly property bool scopeWorkspace: scopeFile.text().trim() === "workspace"
    // The floating dock, or the whole panel, slides off the edge.
    readonly property bool autohide: autohideFile.text().trim() === "on"

    // In dock style the bar is at the top whatever the dock's edge.
    readonly property bool barAtTop: !panelMode || edge === "top"

    property bool dockHidden: Quickshell.env("LUCENT_DOCK_HIDDEN") === "1"
    property bool idleInhibited: false
    property bool systemOpen: false

    // The panel holds the dock's 48px buttons with 5px either side.
    readonly property int barHeight: 38
    readonly property int panelHeight: 58
    // 12px either side in the panel, 4px inside the top bar's islands, which are
    // themselves 6px shorter than the bar.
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
