// The workspace overview: every workspace as a tile, with live previews of its
// windows where they sit. mod + O opens it, on the monitor that has focus.
//
//     ← → ↑ ↓, Tab, Shift+Tab   choose a workspace
//     Enter, or a click         go there
//     1 … 9, 0                  go straight to that workspace
//     Escape, mod + O, or a click outside the tiles
//                               close it
//
// It shows the same workspaces as the bar: 1 to 5 always, 6 to 10 while
// something is on them, and the one in front of you.
//
// Nothing here is a Hyprland plugin. The windows and workspaces come from
// Hyprland's IPC (Hypr.qml, and Quickshell's own tracking), and the previews
// from Hyprland's toplevel export protocol, through Quickshell's
// ScreencopyView. Each window is captured once, when the overview opens, not
// live: a dozen live captures made the pointer lag under VMware, where the
// shell draws without the GPU and every frame of every window is copied
// through memory. A plugin is built against Hyprland's internals and breaks
// with them; hyprexpo, which this replaces as an idea, was dropped by the
// Hyprland team in 2026 for that reason. A window with no capture yet, or none
// at all, shows its app's icon instead.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: win

    property bool open: false
    signal closeRequested()

    // Only the focused monitor gets it: one overview, where you are looking.
    readonly property var monitor: screen ? Hyprland.monitorFor(screen) : null
    readonly property bool focusedHere: !!monitor && !!Hyprland.focusedMonitor
                                        && Hyprland.focusedMonitor.name === monitor.name

    WlrLayershell.namespace: "lucent-overview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    visible: open && focusedHere

    // ── what to show ─────────────────────────────────────────────────────────
    readonly property int active: Hypr.activeWorkspaceOn(screen)
    readonly property var ids: {
        const out = [];
        for (let n = 1; n <= 10; n++)
            if (n <= 5 || Hypr.windowCount(n) > 0 || n === active)
                out.push(n);
        return out;
    }
    property int selected: 0

    onVisibleChanged: {
        if (visible) {
            Hypr.refresh();
            wallpaperFile.reload();
            const i = ids.indexOf(active);
            selected = i >= 0 ? i : 0;
            keys.forceActiveFocus();
        }
    }

    function go(n) {
        win.closeRequested();
        Hypr.focusWorkspace(n);
    }

    // The windows on workspace n, floating ones last so they draw on top.
    function windowsOn(n) {
        return Hypr.clients
            .filter(w => (w.workspace || {}).id === n)
            .sort((a, b) => (a.floating ? 1 : 0) - (b.floating ? 1 : 0));
    }

    // The logical geometry of the monitor a window is on, which its `at` and
    // `size` are measured in. Falls back to this screen.
    function screenOf(w) {
        const m = Hyprland.monitors.values.find(m => m.id === w.monitor);
        const s = m ? Quickshell.screens.find(s => s.name === m.name) : null;
        return s || win.screen;
    }

    function toplevelFor(address) {
        const a = String(address).replace(/^0x/, "");
        return Hyprland.toplevels.values.find(t => String(t.address).replace(/^0x/, "") === a) || null;
    }

    // The wallpaper, as wallpaper.sh records it, behind each tile's windows.
    FileView {
        id: wallpaperFile
        path: Theme.config + "/hypr/.active-wallpaper"
        printErrors: false
    }
    readonly property string wallpaper: {
        const p = wallpaperFile.text().trim();
        return p ? "file://" + p : "";
    }

    // ── layout ───────────────────────────────────────────────────────────────
    // Balanced rows: six workspaces are two rows of three, not five and one.
    readonly property int cols: ids.length <= 5 ? ids.length : Math.ceil(ids.length / 2)
    readonly property int rows: Math.ceil(ids.length / cols)
    readonly property real gap: 28
    readonly property real aspect: screen ? screen.height / screen.width : 9 / 16
    readonly property real tileW: {
        const byWidth = (width * 0.88 - gap * (cols - 1)) / cols;
        const byHeight = ((height * 0.78 - gap * (rows - 1)) / rows) / aspect;
        return Math.max(80, Math.min(byWidth, byHeight));
    }
    readonly property real tileH: tileW * aspect

    // ── drawing ──────────────────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        color: Theme.alpha("crust", 0.93)
        opacity: win.visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }

        MouseArea {
            anchors.fill: parent
            onClicked: win.closeRequested()
        }

        // Rows rather than a Grid, so a short last row is centred.
        Column {
            anchors.centerIn: parent
            spacing: win.gap

            Repeater {
                model: win.rows

                delegate: Row {
                    id: rowOf
                    required property int index
                    readonly property int first: index * win.cols
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: win.gap

                    Repeater {
                        model: win.ids.slice(rowOf.first, rowOf.first + win.cols)

                        delegate: Item {
                            id: tile
                            required property int modelData
                            required property int index
                            readonly property int slot: rowOf.first + index
                            readonly property bool isSelected: win.selected === slot
                            readonly property bool isActive: win.active === modelData

                            width: win.tileW
                            height: win.tileH + label.height + 8

                            Rectangle {
                                id: frame
                                width: win.tileW
                                height: win.tileH
                                radius: 10
                                clip: true
                                color: Theme.c("base")
                                border.width: tile.isSelected ? 4 : 2
                                border.color: tile.isSelected ? Theme.c("mauve")
                                            : tile.isActive ? Theme.c("blue") : Theme.c("surface0")
                                scale: tile.isSelected ? 1.03 : 1
                                Behavior on scale { NumberAnimation { duration: 90 } }

                                Image {
                                    anchors.fill: parent
                                    anchors.margins: frame.border.width
                                    source: win.visible ? win.wallpaper : ""
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize.width: win.tileW
                                    asynchronous: true
                                    opacity: 0.85
                                }

                                Repeater {
                                    model: win.visible ? win.windowsOn(tile.modelData) : []

                                    delegate: Rectangle {
                                        id: wrect
                                        required property var modelData
                                        readonly property var scr: win.screenOf(modelData)
                                        readonly property real k: win.tileW / scr.width
                                        readonly property var tl: win.toplevelFor(modelData.address)

                                        x: (modelData.at[0] - scr.x) * k
                                        y: (modelData.at[1] - scr.y) * k
                                        width: Math.max(8, modelData.size[0] * k)
                                        height: Math.max(8, modelData.size[1] * k)
                                        radius: 5
                                        clip: true
                                        color: Theme.alpha("surface0", 0.92)
                                        border.width: 1
                                        border.color: Theme.c("surface1")

                                        ScreencopyView {
                                            id: shot
                                            anchors.fill: parent
                                            anchors.margins: 1
                                            captureSource: wrect.tl ? wrect.tl.wayland : null
                                            live: false
                                            visible: hasContent
                                        }

                                        Image {
                                            anchors.centerIn: parent
                                            visible: !shot.hasContent
                                            width: Math.min(48, parent.width * 0.5, parent.height * 0.5)
                                            height: width
                                            sourceSize.width: 96
                                            sourceSize.height: 96
                                            source: Apps.windowIcon(wrect.modelData)
                                        }
                                    }
                                }

                                // Over the windows: a click anywhere on the tile goes to the
                                // workspace.
                                MouseArea {
                                    anchors.fill: parent
                                    z: 1
                                    hoverEnabled: true
                                    onEntered: win.selected = tile.slot
                                    onClicked: win.go(tile.modelData)
                                }
                            }

                            Text {
                                id: label
                                anchors.top: frame.bottom
                                anchors.topMargin: 8
                                anchors.horizontalCenter: frame.horizontalCenter
                                text: String(tile.modelData)
                                      + (Hypr.windowCount(tile.modelData) > 0
                                         ? "  ·  " + Hypr.windowCount(tile.modelData)
                                           + (Hypr.windowCount(tile.modelData) === 1 ? " window" : " windows")
                                         : "")
                                color: tile.isSelected ? Theme.c("mauve") : Theme.c("subtext")
                                font.family: Theme.font
                                font.pixelSize: 16
                                font.bold: tile.isSelected
                            }
                        }
                    }
                }
            }
        }
    }

    // ── keys ─────────────────────────────────────────────────────────────────
    Item {
        id: keys
        focus: true

        function move(d) {
            const n = win.ids.length;
            win.selected = ((win.selected + d) % n + n) % n;
        }

        Keys.onPressed: event => {
            const k = event.key;
            if (k === Qt.Key_Escape) {
                win.closeRequested();
            } else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) {
                win.go(win.ids[win.selected]);
            } else if (k === Qt.Key_Backtab || (k === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                move(-1);
            } else if (k === Qt.Key_Tab || k === Qt.Key_Right) {
                move(1);
            } else if (k === Qt.Key_Left) {
                move(-1);
            } else if (k === Qt.Key_Down) {
                if (win.selected + win.cols < win.ids.length) win.selected += win.cols;
            } else if (k === Qt.Key_Up) {
                if (win.selected - win.cols >= 0) win.selected -= win.cols;
            } else if (k >= Qt.Key_1 && k <= Qt.Key_9) {
                win.go(k - Qt.Key_0);
            } else if (k === Qt.Key_0) {
                win.go(10);
            } else {
                return;
            }
            event.accepted = true;
        }
    }
}
