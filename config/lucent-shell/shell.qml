//@ pragma UseQApplication
// lucent-shell: the bar and the dock, drawn by Quickshell.
//
// Started by bar.sh at login (autostart.lua). It reads dock-mode,
// dock-position, dock-pinned and dock-hidden in ~/.config/lucent, and the
// palette theme.sh renders there, colors.css and font.css.
//
// One window per screen in panel style; a top bar and a floating dock per
// screen in dock style. Mode and position are read at start; dock.sh restarts
// the shell when they change. The dock is shown and hidden over IPC, which
// dock.sh sends after writing or removing dock-hidden:
//
//     qs -p ~/.config/lucent-shell ipc call dock hide|show
//
// The workspace overview (OverviewWindow) opens and closes over IPC too, which
// mod + O sends (keybinds.lua):
//
//     qs -p ~/.config/lucent-shell ipc call overview toggle|open|close
//
// And the system overview (SystemWindow), on mod + A or a click on the bar's CPU,
// memory or temperature:
//
//     qs -p ~/.config/lucent-shell ipc call system toggle|open|close
//
// Opening either closes the other.
//
// UseQApplication: the tray's menus are platform menus, which need it.

import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    property bool overviewOpen: false
    onOverviewOpenChanged: if (overviewOpen) Settings.systemOpen = false
    Connections {
        target: Settings
        function onSystemOpenChanged() { if (Settings.systemOpen) root.overviewOpen = false; }
    }

    Variants {
        model: Settings.panelMode ? Quickshell.screens : []
        delegate: PanelBar {
            required property var modelData
            screen: modelData
        }
    }

    Variants {
        model: Settings.panelMode ? [] : Quickshell.screens
        delegate: BarWindow {
            required property var modelData
            screen: modelData
        }
    }

    Variants {
        model: Settings.panelMode ? [] : Quickshell.screens
        delegate: DockWindow {
            required property var modelData
            screen: modelData
        }
    }

    Variants {
        model: Quickshell.screens
        delegate: OverviewWindow {
            required property var modelData
            screen: modelData
            open: root.overviewOpen
            onCloseRequested: root.overviewOpen = false
        }
    }

    Variants {
        model: Quickshell.screens
        delegate: SystemWindow {
            required property var modelData
            screen: modelData
            open: Settings.systemOpen
            onCloseRequested: Settings.systemOpen = false
        }
    }

    IpcHandler {
        target: "system"
        function toggle(): void { Settings.systemOpen = !Settings.systemOpen; }
        function open(): void { Settings.systemOpen = true; }
        function close(): void { Settings.systemOpen = false; }
    }

    IpcHandler {
        target: "overview"
        function toggle(): void { root.overviewOpen = !root.overviewOpen; }
        function open(): void { root.overviewOpen = true; }
        function close(): void { root.overviewOpen = false; }
    }

    IpcHandler {
        target: "dock"
        function show(): void { Settings.dockHidden = false; }
        function hide(): void { Settings.dockHidden = true; }
    }
}
