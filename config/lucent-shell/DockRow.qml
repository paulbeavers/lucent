// The dock's icons: one per app, pinned or running, with a dot per window, then a
// separator, the minimized windows and the launcher. DockWindow and PanelBar
// both draw it.
//
//     left click     open the app, or focus its window; again cycles its windows
//     middle click   a new window
//     right click    its windows, New window, Pin / Unpin, Close
//     drag           reorder the pins; drag a running app in among them to pin
//                    it, or a pinned one up off the dock to unpin it

import QtQuick
import Quickshell
import Quickshell.Hyprland

Row {
    id: dock

    property var screen
    readonly property int workspace: Hypr.activeWorkspaceOn(screen)
    readonly property var apps: Settings.scopeWorkspace
        ? Apps.forWorkspace(Apps.list, workspace) : Apps.list

    // The icons shrink when there are more than fit in this.
    property real maxWidth: Infinity
    readonly property int buttons: apps.length + Hypr.minimized.length + 1
    readonly property int iconSize: Math.max(24, Math.min(40,
        Math.floor((maxWidth - separator.width) / buttons) - spacing - 10))
    readonly property int maxDots: 3
    readonly property int slot: iconSize + 10 + spacing
    // Popups open away from the edge the dock is on.
    readonly property bool popupsBelow: Settings.edge === "top"
    // Something the dock must stay out for: auto-hide waits on it.
    readonly property bool busy: menu.visible || dragIndex >= 0

    // ── dragging ────────────────────────────────────────────────────────────
    // The buttons are only drawn offset while a drag is on, and the order is
    // saved on release.
    property int dragIndex: -1
    property string dragKey: ""
    property bool sliding: false
    property real dragDx: 0
    property real dragDy: 0
    readonly property int pinnedCount: apps.filter(a => a.pinned).length
    readonly property bool dragPinned: dragIndex >= 0 && dragIndex < apps.length
        && apps[dragIndex].pinned
    // Up off the dock (or down, at the top), far enough to mean "remove".
    readonly property bool dragOff: dragPinned
        && (Settings.edge === "top" ? dragDy : -dragDy) > iconSize

    function dropIndex() {
        if (dragIndex < 0 || dragOff)
            return -1;
        const t = dragIndex + Math.round(dragDx / slot);
        if (dragPinned)
            return Math.max(0, Math.min(t, pinnedCount - 1));
        // A running app pins only if it is dragged in among the pins.
        return t < dragIndex ? Math.max(0, Math.min(t, pinnedCount)) : -1;
    }

    function offsetFor(index) {
        if (dragIndex < 0)
            return 0;
        if (index === dragIndex)
            return dragDx;
        const t = dropIndex();
        if (t < 0 || t === dragIndex)
            return 0;
        if (dragIndex < t && index > dragIndex && index <= t)
            return -slot;
        if (t < dragIndex && index >= t && index < dragIndex)
            return slot;
        return 0;
    }

    function startDrag(index) {
        dragKey = apps[index].key;
        dragIndex = index;
        sliding = true;
        Hypr.holdRefresh = true;
    }

    function resetDrag() {
        // First, so that the offsets go at once: the buttons are about to take
        // their new places, and would slide there from the wrong side.
        sliding = false;
        dragIndex = -1;
        dragDx = 0;
        dragDy = 0;
        Hypr.holdRefresh = menu.visible;
    }

    function endDrag() {
        const a = apps[dragIndex];
        const t = dropIndex();
        const off = dragOff;
        resetDrag();
        if (!a)
            return;
        if (off)
            Apps.unpin(a.key);
        else if (t >= 0 && (t !== apps.indexOf(a) || !a.pinned))
            Apps.pinAt(a.key, t, apps.filter(x => x.pinned).map(x => x.key));
    }

    // Refreshes are held, but an app being installed or removed still changes the
    // list, and dragIndex may no longer be the app being dragged.
    onAppsChanged: if (dragIndex >= 0 && (apps[dragIndex] || {}).key !== dragKey) resetDrag()

    spacing: 2

    // ScriptModel keeps each app's button across changes. With a plain list every
    // change builds them all again, and a click is lost if that happens between
    // the press and the release.
    Repeater {
        model: ScriptModel {
            objectProp: "key"
            values: dock.apps
        }

        delegate: Rectangle {
            id: button
            required property var modelData
            required property int index
            readonly property var app: modelData
            readonly property bool dragged: dock.dragIndex === index

            width: dock.iconSize + 10
            height: dock.iconSize + 8
            anchors.verticalCenter: parent.verticalCenter
            radius: 10
            z: dragged ? 10 : 0
            opacity: dragged && dock.dragOff ? 0.35 : 1
            transform: Translate {
                x: dock.offsetFor(button.index)
                Behavior on x {
                    enabled: dock.sliding && !button.dragged
                    NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
                }
            }
            color: app.active || dragged ? Theme.alpha("surface1", 0.9)
                 : mouse.containsMouse ? Theme.alpha("surface1", 0.7)
                 : "transparent"

            Column {
                anchors.centerIn: parent
                spacing: 2

                // The dots are on the side nearest the screen's edge.
                Dots { visible: Settings.edge === "top"; app: button.app }
                Image {
                    id: icon
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: dock.iconSize
                    height: dock.iconSize
                    // Qt multiplies this by the screen's scale, which is what
                    // keeps the icon sharp at 1.33.
                    sourceSize.width: dock.iconSize
                    sourceSize.height: dock.iconSize
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                    source: button.app.icon
                }
                Dots { visible: Settings.edge === "bottom"; app: button.app }
            }

            SequentialAnimation {
                running: button.app.launching
                loops: Animation.Infinite
                onStopped: icon.opacity = 1
                NumberAnimation {
                    target: icon; property: "opacity"; to: 0.35
                    duration: 450; easing.type: Easing.InOutQuad
                }
                NumberAnimation {
                    target: icon; property: "opacity"; to: 1
                    duration: 450; easing.type: Easing.InOutQuad
                }
            }

            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

                property real pressX: 0
                property real pressY: 0
                property bool dragging: false
                property bool swallowClick: false

                onPressed: event => {
                    pressX = event.x;
                    pressY = event.y;
                    swallowClick = false;
                }
                onPositionChanged: event => {
                    if (!(event.buttons & Qt.LeftButton))
                        return;
                    const dx = event.x - pressX;
                    const dy = event.y - pressY;
                    // Only an app with a desktop file can be pinned, so only
                    // those drag.
                    if (!dragging && button.app.entry
                            && Math.abs(dx) + Math.abs(dy) > 10) {
                        dragging = true;
                        dock.startDrag(button.index);
                    }
                    if (dragging) {
                        dock.dragDx = dx;
                        dock.dragDy = dy;
                    }
                }
                onReleased: {
                    if (dragging) {
                        dragging = false;
                        swallowClick = true;
                        dock.endDrag();
                    }
                }
                onCanceled: {
                    if (dragging) {
                        dragging = false;
                        dock.resetDrag();
                    }
                }
                onClicked: event => {
                    if (swallowClick) {
                        swallowClick = false;
                        return;
                    }
                    if (event.button === Qt.LeftButton)
                        Apps.activate(button.app, dock.workspace);
                    else if (event.button === Qt.MiddleButton)
                        Apps.launch(button.app);
                    else
                        menu.openFor(button, button.app);
                }
            }

            HoverTip {
                text: button.app.name
                below: dock.popupsBelow
                hovered: mouse.containsMouse && !menu.visible && !button.dragged
            }
        }
    }

    Item {
        id: separator
        width: 14
        height: dock.iconSize
        anchors.verticalCenter: parent.verticalCenter
        Rectangle {
            anchors.centerIn: parent
            width: 2
            height: parent.height - 8
            color: Theme.alpha("surface1", 0.9)
        }
    }

    // Minimized windows. A smaller icon on a card, so that it reads as a window
    // put away rather than another app.
    Repeater {
        model: ScriptModel {
            objectProp: "address"
            values: Hypr.minimized
        }

        delegate: Rectangle {
            id: parked
            required property var modelData
            readonly property var win: modelData
            readonly property string title: String(win.title || win.class || "").trim()

            width: dock.iconSize + 10
            height: dock.iconSize + 8
            anchors.verticalCenter: parent.verticalCenter
            radius: 10
            color: parkedMouse.containsMouse ? Theme.alpha("surface1", 0.7) : "transparent"

            Rectangle {
                anchors.centerIn: parent
                width: dock.iconSize - 2
                height: dock.iconSize - 6
                radius: 7
                color: Theme.alpha("surface0", 0.9)
                border.width: 1
                border.color: Theme.alpha("surface1", 0.9)

                Image {
                    anchors.centerIn: parent
                    width: Math.round(dock.iconSize * 0.65)
                    height: width
                    sourceSize.width: width
                    sourceSize.height: width
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                    source: Apps.windowIcon(parked.win)
                }
            }

            MouseArea {
                id: parkedMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: event => {
                    if (event.button === Qt.LeftButton)
                        Hypr.restoreWindow(parked.win.address, dock.workspace);
                    else
                        menu.openWith(parked, [
                            { label: "Restore", run: () => Hypr.restoreWindow(parked.win.address, dock.workspace) },
                            { separator: true },
                            { label: "Close window", run: () => Hypr.closeWindow(parked.win.address) }
                        ]);
                }
            }

            HoverTip {
                text: parked.title.length > 60 ? parked.title.slice(0, 59) + "…" : parked.title
                below: dock.popupsBelow
                hovered: parkedMouse.containsMouse && !menu.visible
            }
        }
    }

    // All apps. Drawn here because Qt would not recolour a symbolic icon to the
    // theme.
    Rectangle {
        width: dock.iconSize + 10
        height: dock.iconSize + 8
        anchors.verticalCenter: parent.verticalCenter
        radius: 10
        color: launcherMouse.containsMouse ? Theme.alpha("surface1", 0.7) : "transparent"

        Grid {
            anchors.centerIn: parent
            columns: 3
            spacing: dock.iconSize / 10
            Repeater {
                model: 9
                delegate: Rectangle {
                    width: dock.iconSize * 0.15
                    height: width
                    radius: width / 4
                    color: launcherMouse.containsMouse ? Theme.c("text") : Theme.c("subtext")
                }
            }
        }

        MouseArea {
            id: launcherMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: Apps.openLauncher()
        }

        HoverTip {
            text: "All apps"
            below: dock.popupsBelow
            hovered: launcherMouse.containsMouse
        }
    }

    // A dot per window, minimized ones included: the app is running.
    component Dots: Row {
        property var app
        anchors.horizontalCenter: parent.horizontalCenter
        height: 4
        spacing: 3
        Repeater {
            model: Math.min(app.windows.length + app.minimized.length, dock.maxDots)
            delegate: Rectangle {
                width: 4
                height: 4
                radius: 2
                color: app.urgent ? Theme.c("red")
                     : app.active ? Theme.c("blue")
                     : Theme.c("subtext")
            }
        }
    }

    // The right-click menu. Refreshes are held while it is open, because an app
    // that goes away would take the button it is anchored to.
    PopupWindow {
        id: menu

        property var items: []
        property Item target: null
        property real menuWidth: 160

        function shorten(title) {
            title = String(title).trim();
            return title.length > 48 ? title.slice(0, 47) + "…" : title;
        }

        function openFor(item, a) {
            const list = [];
            for (const w of a.windows)
                list.push({ label: shorten(w.title || a.name), run: () => Hypr.focusWindow(w.address) });
            for (const w of a.minimized)
                list.push({
                    label: shorten(w.title || a.name) + "  (minimized)",
                    run: () => Hypr.restoreWindow(w.address, dock.workspace)
                });
            if (list.length)
                list.push({ separator: true });
            if (a.entry) {
                list.push({ label: "New window", run: () => Apps.launch(a) });
                list.push(a.pinned
                    ? { label: "Unpin from dock", run: () => Apps.unpin(a.key) }
                    : { label: "Pin to dock", run: () => Apps.pin(a.key) });
            }
            if (a.windows.length) {
                list.push({ separator: true });
                list.push({
                    label: a.windows.length === 1 ? "Close window"
                         : "Close all " + a.windows.length + " windows",
                    run: () => Apps.closeAll(a)
                });
            }
            openWith(item, list);
        }

        function openWith(item, list) {
            let widest = 160;
            for (const it of list) {
                if (it.separator)
                    continue;
                metrics.text = it.label;
                widest = Math.max(widest, Math.ceil(metrics.advanceWidth) + 20);
            }
            menuWidth = widest;
            items = list;
            target = item;
            Hypr.holdRefresh = true;
            visible = true;
        }

        function dismiss() {
            visible = false;
        }

        onVisibleChanged: if (!visible && dock.dragIndex < 0) Hypr.holdRefresh = false

        anchor.window: dock.QsWindow.window
        anchor.item: target
        anchor.edges: dock.popupsBelow ? Edges.Bottom : Edges.Top
        anchor.gravity: dock.popupsBelow ? Edges.Bottom : Edges.Top
        anchor.adjustment: PopupAdjustment.Slide
        color: "transparent"
        implicitWidth: menuWidth + 12
        implicitHeight: menuColumn.implicitHeight + 12

        TextMetrics {
            id: metrics
            font.family: Theme.font
            font.pixelSize: 13
        }

        // A click anywhere outside the menu closes it.
        HyprlandFocusGrab {
            windows: [menu]
            active: menu.visible
            onCleared: menu.dismiss()
        }

        Rectangle {
            anchors.fill: parent
            radius: 12
            color: Theme.c("base")
            border.width: 2
            border.color: Theme.c("surface1")

            Column {
                id: menuColumn
                anchors.centerIn: parent
                width: menu.menuWidth

                Repeater {
                    model: menu.items
                    delegate: Item {
                        id: menuItem
                        required property var modelData
                        width: menuColumn.width
                        height: modelData.separator ? 7 : itemText.implicitHeight + 8

                        Rectangle {
                            visible: menuItem.modelData.separator === true
                            anchors.centerIn: parent
                            width: parent.width - 8
                            height: 1
                            color: Theme.c("surface1")
                        }

                        Rectangle {
                            visible: !menuItem.modelData.separator
                            anchors.fill: parent
                            radius: 8
                            color: itemMouse.containsMouse ? Theme.c("surface0") : "transparent"

                            Label {
                                id: itemText
                                anchors.verticalCenter: parent.verticalCenter
                                x: 10
                                text: menuItem.modelData.label || ""
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: itemMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    const run = menuItem.modelData.run;
                                    menu.dismiss();
                                    run();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
