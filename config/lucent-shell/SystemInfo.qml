pragma Singleton

// What the system overview shows beside Sys's figures: the busiest processes
// (top), the machine's facts and disks (fastfetch) and its health
// (scripts/health.sh). Nothing here runs while the overview is closed.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: info

    function gib(bytes) {
        return (bytes / 1073741824).toFixed(bytes >= 107374182400 ? 0 : 1) + " GiB";
    }

    readonly property bool open: Settings.systemOpen
    onOpenChanged: updatesTried = false

    // ── processes ────────────────────────────────────────────────────────────
    // top rather than ps, whose %CPU is an average since each process started.
    // Columns are found by name in its header, since a toprc can reorder them.
    readonly property int processLimit: 30
    property var processes: []          // column name → value
    property string tasks: ""
    property var columns: []
    property var pending: []
    property int frame: 0

    function readTop(raw) {
        // A line can arrive with the blank line before it still attached.
        const line = raw.replace(/^[\r\n]+/, "");
        if (line.startsWith("top -")) {
            frame++;
            pending = [];
            columns = [];
            return;
        }
        const count = line.match(/^Tasks:\s*(\d+) total,\s*(\d+) running/);
        if (count) {
            tasks = count[1] + " tasks, " + count[2] + " running";
            return;
        }
        const f = line.trim().split(/\s+/);
        if (f[0] === "PID") {
            columns = f;
            return;
        }
        // The first frame is measured since boot.
        if (frame < 2 || !columns.length || f.length < columns.length || pending.length >= processLimit)
            return;
        const row = {};
        columns.forEach((name, i) => row[name] = f[i]);
        const last = columns.length - 1;
        row[columns[last]] = f.slice(last).join(" ");
        pending = pending.concat([row]);
        if (pending.length === processLimit)
            processes = pending;
    }

    Process {
        command: ["env", "LC_ALL=C", "top", "-b", "-d", "2", "-o", "%CPU", "-w", "512"]
        running: info.open
        onRunningChanged: if (running) info.frame = 0
        stdout: SplitParser { onRead: data => info.readTop(data) }
    }

    // ── fastfetch ────────────────────────────────────────────────────────────
    property var facts: ({})            // module → its result
    property real factsAt: 0

    // Disks, less read-only media such as an install ISO, which is always full.
    readonly property var disks: (facts.Disk || []).filter(d =>
        ["iso9660", "squashfs", "udf"].indexOf(d.filesystem) < 0 && d.bytes && d.bytes.total > 0)

    Process {
        running: info.open
        // Through the login shell, because fastfetch reports whatever started it
        // as the shell. The `; true` stops that shell from exec'ing fastfetch.
        command: [Quickshell.env("SHELL") || "/bin/sh", "-c",
                  "fastfetch --format json -s Title:OS:Host:Kernel:Uptime:Packages:Shell:Display:WM:Theme:Icons:Font:Cursor:CPU:GPU:Memory:Swap:Disk:LocalIp:Battery; true"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text === "")
                    return;
                const out = {};
                for (const m of JSON.parse(text))
                    if (m.result !== undefined && !m.error)
                        out[m.type] = m.result;
                info.facts = out;
                info.factsAt = Date.now();
            }
        }
    }

    // ── health ───────────────────────────────────────────────────────────────
    property var health: []             // { level, label, detail }
    property bool healthKnown: false
    readonly property int problems: health.filter(h => h.level !== "note").length
    readonly property bool checkingUpdates: updatesProc.running
    // The update count needs the network, so it is tried once each time the
    // overview opens rather than on every check.
    property bool updatesTried: false

    function readHealth(text) {
        const lines = text.split("\n").filter(l => l !== "");
        healthKnown = lines[lines.length - 1] === "end";
        health = lines.map(l => l.split("\t")).filter(f => f.length === 3)
                      .map(f => ({ level: f[0], label: f[1], detail: f[2] }));
        if (lines.indexOf("stale") >= 0 && !updatesTried) {
            updatesTried = true;
            updatesProc.running = true;
        }
    }

    Process {
        id: healthProc
        command: ["sh", Quickshell.shellPath("scripts/health.sh")]
        stdout: StdioCollector { onStreamFinished: info.readHealth(text) }
    }

    Process {
        id: updatesProc
        command: ["sh", Quickshell.shellPath("scripts/health.sh"), "updates"]
        onExited: healthProc.running = true
    }

    Timer {
        interval: 10000
        running: info.open
        repeat: true
        triggeredOnStart: true
        onTriggered: healthProc.running = true
    }
}
