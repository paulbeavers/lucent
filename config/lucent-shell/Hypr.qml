pragma Singleton

// Hyprland: the windows, the submap, and the dispatches.
//
// Dispatches go through hyprctl, in Lua: Quickshell 0.2.1's Hyprland.dispatch
// does not know about Lua configs.
//
// The windows are `hyprctl -j clients`, read again after window and workspace
// events, never on a timer, and not while the dock's menu is open or an icon is
// being dragged (holdRefresh), which would take them from under the pointer.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: hypr

    property var clients: []      // mapped, outside special workspaces, oldest first
    property var minimized: []    // on special:minimized, most recently focused first
    readonly property string minimizedWorkspace: "special:minimized"
    property string activeAddress: ""   // "" with no window focused
    property var urgent: ({})           // address → true, until it has focus
    property string submap: ""
    property bool holdRefresh: false
    property bool stale: false

    readonly property var events: [
        "openwindow", "closewindow", "activewindowv2", "movewindowv2",
        "workspacev2", "createworkspacev2", "destroyworkspacev2",
        "moveworkspacev2", "focusedmonv2"
    ]

    // The windows have been read again: clients and minimized together.
    signal refreshed()

    onHoldRefreshChanged: if (!holdRefresh && stale) refreshTimer.restart()

    function luaString(s) {
        return '"' + String(s).replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';
    }

    function dispatch(lua) {
        Quickshell.execDetached(["hyprctl", "dispatch", lua]);
    }

    // In order: separate processes would race.
    function dispatchAll(luas) {
        Quickshell.execDetached(["hyprctl", "--batch",
            luas.map(l => "dispatch " + l).join(" ; ")]);
    }

    function windowSelector(address) {
        return luaString("address:" + address);
    }

    function minimizeWindow(address) {
        dispatch("hl.dsp.window.move({ workspace = " + luaString(minimizedWorkspace)
            + ", follow = false, window = " + windowSelector(address) + " })");
    }

    // A silent move, then focus: see minimize.lua. A named workspace has no
    // positive id; "e+0" is the one in front of you.
    function restoreWindow(address, workspaceId) {
        const target = workspaceId > 0 ? String(workspaceId) : luaString("e+0");
        dispatchAll([
            "hl.dsp.window.move({ workspace = " + target
                + ", follow = false, window = " + windowSelector(address) + " })",
            "hl.dsp.focus({ window = " + windowSelector(address) + " })"
        ]);
    }

    function focusWindow(address) {
        dispatch("hl.dsp.focus({ window = " + windowSelector(address) + " })");
    }

    function closeWindow(address) {
        dispatch("hl.dsp.window.close({ window = " + windowSelector(address) + " })");
    }

    function focusWorkspace(n) {
        dispatch("hl.dsp.focus({ workspace = " + n + " })");
    }

    // "m-1" / "m+1": the previous or next workspace on this monitor.
    function focusWorkspaceRelative(spec) {
        dispatch("hl.dsp.focus({ workspace = " + luaString(spec) + " })");
    }

    function windowCount(workspaceId) {
        let n = 0;
        for (const w of clients)
            if ((w.workspace || {}).id === workspaceId)
                n++;
        return n;
    }

    function hasUrgent(workspaceId) {
        return clients.some(w => (w.workspace || {}).id === workspaceId && urgent[w.address]);
    }

    function activeWorkspaceOn(screen) {
        const m = screen ? Hyprland.monitorFor(screen) : null;
        return m && m.activeWorkspace ? m.activeWorkspace.id : -1;
    }

    // focusHistoryID 0 is not the same thing: the last window keeps it on an
    // empty workspace, where nothing has focus.
    function setActive(address) {
        activeAddress = address;
        if (urgent[address]) {
            const next = Object.assign({}, urgent);
            delete next[address];
            urgent = next;
        }
    }

    function refresh() {
        if (holdRefresh) {
            stale = true;
            return;
        }
        stale = false;
        if (clientsProc.running)
            clientsProc.again = true;
        else
            clientsProc.running = true;
    }

    Process {
        id: clientsProc
        property bool again: false
        command: ["hyprctl", "-j", "clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list;
                try {
                    list = JSON.parse(text);
                } catch (e) {
                    return;     // Hyprland did not answer: keep what there was
                }
                const named = w => String((w.workspace || {}).name || "");
                const real = w => w.mapped !== false && (w.class || w.initialClass);
                hypr.clients = list.filter(w => real(w) && !named(w).startsWith("special"));
                hypr.minimized = list
                    .filter(w => real(w) && named(w) === hypr.minimizedWorkspace)
                    .sort((a, b) => (a.focusHistoryID ?? 1e9) - (b.focusHistoryID ?? 1e9));
                hypr.refreshed();
            }
        }
        onExited: {
            if (again) {
                again = false;
                running = true;
            }
        }
    }

    // Events arrive in bursts (a window opening is four or five); one read
    // covers the lot.
    Timer {
        id: refreshTimer
        interval: 40
        onTriggered: hypr.refresh()
    }

    // Some programs animate their title, and only the dock's menu and tooltips
    // show one.
    Timer {
        id: titleTimer
        interval: 1000
        onTriggered: hypr.refresh()
    }

    // The window that had focus before there were events to say so.
    Process {
        running: true
        command: ["hyprctl", "-j", "activewindow"]
        stdout: StdioCollector {
            onStreamFinished: {
                const address = /"address": "(0x[0-9a-f]+)"/.exec(text);
                if (address && hypr.activeAddress === "")
                    hypr.setActive(address[1]);
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "submap")
                hypr.submap = event.data;
            else if (event.name === "urgent")
                hypr.urgent = Object.assign({ ["0x" + event.data]: true }, hypr.urgent);
            else if (event.name === "windowtitlev2")
                titleTimer.start();
            if (event.name === "activewindowv2")
                hypr.setActive(event.data ? "0x" + event.data : "");
            if (hypr.events.indexOf(event.name) >= 0)
                refreshTimer.restart();
        }
    }

    Component.onCompleted: refresh()
}
