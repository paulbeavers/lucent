//@ pragma UseQApplication
// lucent-shell: the bar and the dock, drawn by Quickshell.
//
// Started by bar.sh. Panel style is one window per screen, dock style a top bar
// and a floating dock. dock.sh and the keybinds reach it over IPC:
//
//     qs -p ~/.config/lucent-shell ipc call dock      hide|show
//     qs -p ~/.config/lucent-shell ipc call overview  toggle|open|close
//     qs -p ~/.config/lucent-shell ipc call system    toggle|open|close
//
// UseQApplication: the tray's menus are platform menus, which need it.

import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    // Opening one overview closes the other.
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
