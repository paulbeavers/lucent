// The system overview: what fastfetch says about the machine, beside live
// graphs of the CPU, memory and network and a bar for each disk. mod + A opens it, on
// the focused monitor, over the dimmed desktop, like the workspace overview.
// Escape, mod + A again, or a click outside the card closes it.
//
// Below the graphs, the busiest processes, as top lists them. Below the facts,
// Health: what needs attention, from scripts/health.sh.
//
// The facts are fastfetch's own, from `fastfetch --format json`, read each
// time it opens (it takes some tens of milliseconds). The graphs are /proc:
// /proc/stat and /proc/meminfo, sampled every second while it is open and
// every two while it is not, so it opens on a minute or two of history
// rather than an empty graph. The CPU figure is the same sum the bar's uses
// (Sys.qml), and memory is MemTotal less MemAvailable, as there. The
// temperature beside the CPU figure is Sys's own, so it always agrees with the
// bar's; a machine with no CPU sensor, such as a VM, shows none.
//
// The network graph is /proc/net/dev, read with the others: bytes in and out
// per second, summed over the real interfaces. Loopback, containers' and
// VMs' bridges and virtual ends, and VPN tunnels are left out, since their
// traffic also crosses a real interface and would be counted twice. It has
// no fixed top, so it is scaled to the busiest second in its history.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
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

    onVisibleChanged: {
        if (visible) {
            if (!ffProc.running) ffProc.running = true;
            updatesTried = false;
            keys.forceActiveFocus();
        }
    }

    // ── samples ──────────────────────────────────────────────────────────────
    readonly property int historyLength: 120
    property var cpuHistory: []      // 0..1, oldest first
    property var memHistory: []      // 0..1
    property real cpuNow: 0
    property var cores: []           // 0..1 per logical CPU
    property var lastTotals: null    // { cpu: {idle,total}, cpu0: … }
    property real memTotal: 0        // kB
    property real memUsed: 0
    property real swapTotal: 0
    property real swapUsed: 0
    property real now: Date.now()

    property var rxHistory: []       // bytes per second, oldest first
    property var txHistory: []
    property real rxNow: 0
    property real txNow: 0
    property var lastNet: null       // { rx, tx, t }
    readonly property real netScale: {
        // The busiest second in view, with a floor so an idle link's few
        // packets do not fill the graph.
        let m = 16384;
        for (const v of rxHistory) if (v > m) m = v;
        for (const v of txHistory) if (v > m) m = v;
        return m;
    }

    function skipIface(name) {
        return /^(lo|veth|docker|br-|virbr|vnet|tun|tap|wg|tailscale|zt)/.test(name);
    }

    function rate(b) {
        if (b >= 1048576) return (b / 1048576).toFixed(1) + " MiB/s";
        if (b >= 1024) return Math.round(b / 1024) + " KiB/s";
        return Math.round(b) + " B/s";
    }


    function push(list, v) {
        const out = list.concat([v]);
        return out.length > historyLength ? out.slice(out.length - historyLength) : out;
    }

    function parseProc(text) {
        const totals = {};
        const mem = {};
        let rx = 0, tx = 0;
        for (const line of text.split("\n")) {
            // /proc/net/dev: "  name: rx_bytes … (8 receive fields) tx_bytes …".
            // A large counter can touch the colon, so split on it first.
            const nd = line.match(/^\s*([^\s:]+):\s*(\d+(?:\s+\d+){15})\s*$/);
            if (nd) {
                if (!skipIface(nd[1])) {
                    const v = nd[2].split(/\s+/).map(Number);
                    rx += v[0];
                    tx += v[8];
                }
                continue;
            }
            const f = line.trim().split(/\s+/);
            if (/^cpu\d*$/.test(f[0])) {
                const v = f.slice(1).map(Number);
                totals[f[0]] = { idle: v[3] + (v[4] || 0), total: v.reduce((a, b) => a + b, 0) };
            } else if (f[0] && f[0].endsWith(":")) {
                mem[f[0].slice(0, -1)] = Number(f[1]);
            }
        }
        const use = key => {
            const a = lastTotals ? lastTotals[key] : null, b = totals[key];
            if (!a || !b || b.total <= a.total) return 0;
            return Math.max(0, Math.min(1, 1 - (b.idle - a.idle) / (b.total - a.total)));
        };
        if (lastTotals) {
            cpuNow = use("cpu");
            cpuHistory = push(cpuHistory, cpuNow);
            const c = [];
            for (let i = 0; ("cpu" + i) in totals; i++)
                c.push(use("cpu" + i));
            cores = c;
        }
        lastTotals = totals;

        memTotal = mem.MemTotal || 0;
        memUsed = memTotal - (mem.MemAvailable || 0);
        swapTotal = mem.SwapTotal || 0;
        swapUsed = swapTotal - (mem.SwapFree || 0);
        if (memTotal > 0)
            memHistory = push(memHistory, memUsed / memTotal);

        const t = Date.now();
        // A counter that went backwards (an interface went away) gives no
        // sample rather than a negative one.
        if (lastNet && t > lastNet.t && rx >= lastNet.rx && tx >= lastNet.tx) {
            const dt = (t - lastNet.t) / 1000;
            rxNow = (rx - lastNet.rx) / dt;
            txNow = (tx - lastNet.tx) / dt;
            rxHistory = push(rxHistory, rxNow);
            txHistory = push(txHistory, txNow);
        }
        lastNet = { rx: rx, tx: tx, t: t };
        now = t;
    }

    Process {
        id: procProc
        command: ["cat", "/proc/stat", "/proc/meminfo", "/proc/net/dev"]
        stdout: StdioCollector { onStreamFinished: win.parseProc(text) }
    }

    Timer {
        interval: win.visible ? 1000 : 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!procProc.running) procProc.running = true
    }

    // ── processes ────────────────────────────────────────────────────────────
    // top itself, in batch mode, every 2s while the overview is open: its %CPU
    // is over the interval, where ps's is an average since each process
    // started. Columns are found by name in its header, so a toprc that
    // reorders them changes nothing. Its first frame is measured since boot
    // and is skipped.
    property var procs: []
    property string tasks: ""
    property var topCols: []
    property var topRows: []
    property int topFrame: 0
    readonly property int procLimit: 30

    function topLine(raw) {
        // Lines can arrive with the blank line before them still attached.
        const line = raw.replace(/^[\r\n]+/, "");
        if (line.startsWith("top -")) {
            topFrame++;
            topRows = [];
            topCols = [];
            return;
        }
        const t = line.match(/^Tasks:\s*(\d+) total,\s*(\d+) running/);
        if (t) {
            tasks = t[1] + " tasks, " + t[2] + " running";
            return;
        }
        const f = line.trim().split(/\s+/);
        if (f[0] === "PID") {
            topCols = f;
            return;
        }
        if (!topCols.length || f.length < topCols.length || topRows.length >= procLimit)
            return;
        const row = {};
        for (let i = 0; i < topCols.length - 1; i++)
            row[topCols[i]] = f[i];
        row[topCols[topCols.length - 1]] = f.slice(topCols.length - 1).join(" ");
        // Reassigned, not pushed: a list in a var property is not reliably
        // changed in place.
        topRows = topRows.concat([row]);
        if (topFrame >= 2 && topRows.length === procLimit)
            procs = topRows;
    }

    // top's RES: KiB as a bare number, or already scaled ("1.2g").
    function kib(v) {
        const s = String(v || "");
        if (!/^\d+$/.test(s)) return s.toUpperCase();
        const k = Number(s);
        return k >= 1048576 ? (k / 1048576).toFixed(1) + "G"
             : k >= 1024 ? Math.round(k / 1024) + "M" : k + "K";
    }

    Process {
        id: topProc
        command: ["env", "LC_ALL=C", "top", "-b", "-d", "2", "-o", "%CPU", "-w", "512"]
        running: win.visible
        onRunningChanged: if (running) win.topFrame = 0
        stdout: SplitParser { onRead: data => win.topLine(data) }
    }

    // ── fastfetch ────────────────────────────────────────────────────────────
    property var ff: ({})            // module type → result
    property real ffAt: 0

    Process {
        id: ffProc
        // Through the login shell: fastfetch reports the process that started
        // it as the shell, which would otherwise be Quickshell. The `; true`
        // stops the shell from exec'ing fastfetch in its own place.
        command: [Quickshell.env("SHELL") || "/bin/sh", "-c",
                  "fastfetch --format json -s Title:OS:Host:Kernel:Uptime:Packages:Shell:Display:WM:Theme:Icons:Font:Cursor:CPU:GPU:Memory:Swap:Disk:LocalIp:Battery; true"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = {};
                try {
                    for (const m of JSON.parse(text))
                        if (m.result !== undefined && !m.error)
                            out[m.type] = m.result;
                } catch (e) {}
                win.ff = out;
                win.ffAt = Date.now();
            }
        }
    }

    function gib(bytes) {
        return (bytes / 1073741824).toFixed(bytes >= 107374182400 ? 0 : 1) + " GiB";
    }

    function uptimeText() {
        const u = ff.Uptime;
        if (!u) return "";
        let s = Math.floor((u.uptime + (now - ffAt)) / 1000);
        const d = Math.floor(s / 86400); s -= d * 86400;
        const h = Math.floor(s / 3600); s -= h * 3600;
        const m = Math.floor(s / 60);
        return (d ? d + "d " : "") + (d || h ? h + "h " : "") + m + "m";
    }

    // A short screen, such as a 13" MacBook's at scale 2, has no room for every
    // fact above Health, so the least useful ones, memory (which
    // has its own card) and the palette go.
    readonly property bool compact: card.height < 800
    // Below this, as on either MacBook at scale 2, the amounts do not fit
    // beside the Memory card's title, so they go under its graph.
    readonly property bool narrow: card.width < 1400
    readonly property string memText: (memUsed / 1048576).toFixed(1) + " / " + gib(memTotal * 1024)

    // fastfetch's results, as the lines it would print.
    readonly property var rows: {
        const f = ff, r = [];
        const add = (icon, color, label, value) => { if (value) r.push({ icon, color, label, value }); };
        if (f.Host) add("\uf108", "blue", "Host", f.Host.name + (f.Host.vendor ? "  (" + f.Host.vendor + ")" : ""));
        if (f.Kernel) add("\uf17c", "sapphire", "Kernel", f.Kernel.release);
        if (f.Uptime) add("\uf017", "teal", "Uptime", uptimeText());
        if (f.Packages) {
            const parts = Object.keys(f.Packages).filter(k => k !== "all" && f.Packages[k] > 0)
                                .map(k => f.Packages[k] + " (" + k + ")");
            add("\uf187", "green", "Packages", parts.join(", "));
        }
        if (f.Shell) add("\uf120", "yellow", "Shell", f.Shell.prettyName + " " + (f.Shell.version || ""));
        if (f.Display) add("\uf26c", "peach", "Display", f.Display.map(d =>
            d.output.width + "x" + d.output.height + " @ " + Math.round(d.output.refreshRate) + " Hz"
            + (d.scaled && d.scaled.width !== d.output.width ? "  (as " + d.scaled.width + "x" + d.scaled.height + ")" : "")).join(", "));
        if (f.WM) add("\uf2d2", "mauve", "WM", f.WM.prettyName + " " + (f.WM.version || "") + " (" + f.WM.protocolName + ")");
        if (f.Theme) add("\uf1fc", "pink", "Theme", f.Theme.theme2 || f.Theme.theme1);
        if (f.Icons && !compact) add("\uf03e", "pink", "Icons", f.Icons.icons2 || f.Icons.icons1);
        if (f.Font && !compact) add("\uf031", "lavender", "Font", f.Font.display);
        if (f.Cursor && !compact) add("\uf245", "lavender", "Cursor", f.Cursor.theme + (f.Cursor.size ? " (" + f.Cursor.size + "px)" : ""));
        if (f.CPU) add("\uf4bc", "peach", "CPU", f.CPU.cpu + "  (" + f.CPU.cores.logical + ")"
                       + (f.CPU.frequency && f.CPU.frequency.max ? " @ " + (f.CPU.frequency.max / 1000).toFixed(2) + " GHz" : ""));
        if (f.GPU) add("\uf2db", "red", "GPU", f.GPU.map(g => (g.vendor ? g.vendor + " " : "") + g.name).join(", "));
        if (f.Memory && !compact) add("\uefc5", "mauve", "Memory", gib(f.Memory.used) + " / " + gib(f.Memory.total));
        if (f.LocalIp) add("\uf0ac", "blue", "Local IP", f.LocalIp.map(i => i.ipv4 + " (" + i.name + ")").join(", "));
        if (f.Battery && f.Battery.length) add("\uf240", "green", "Battery", f.Battery.map(b => Math.round(b.capacity) + "% " + (b.status || "")).join(", "));
        return r;
    }

    // Disks as fastfetch lists them, less read-only media such as an install
    // ISO, which is always full and says nothing.
    readonly property var disks: (ff.Disk || []).filter(d =>
        ["iso9660", "squashfs", "udf"].indexOf(d.filesystem) < 0 && d.bytes && d.bytes.total > 0)

    function distroIcon() {
        const os = ff.OS || {};
        const ids = [os.id || "", os.idLike || ""].join(" ");
        if (/arch/.test(ids)) return "\uf303";
        if (/fedora/.test(ids)) return "\uf30a";
        if (/ubuntu|debian/.test(ids)) return "\uf31b";
        return "\uf17c";
    }

    // ── health ───────────────────────────────────────────────────────────────
    // scripts/health.sh, every 10s while the overview is open: quick and
    // local. The update count needs the network, so it is fetched apart, when
    // the script calls it stale, and at most once each time this opens: offline
    // it would otherwise be tried every 10s.
    property var health: []          // { level, label, detail }
    property bool healthKnown: false
    property bool updatesTried: false
    readonly property int problems: health.filter(h => h.level !== "note").length

    function parseHealth(text) {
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
        stdout: StdioCollector { onStreamFinished: win.parseHealth(text) }
    }

    Process {
        id: updatesProc
        command: ["sh", Quickshell.shellPath("scripts/health.sh"), "updates"]
        onExited: healthProc.running = true
    }

    Timer {
        interval: 10000
        running: win.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!healthProc.running) healthProc.running = true
    }

    // ── drawing ──────────────────────────────────────────────────────────────
    component Graph: Canvas {
        id: g
        property var values: []
        property color lineColor: Theme.c("blue")
        // An optional second line, drawn over the first (the network's sent
        // beside its received). Values are divided by scale, so 0..1 by
        // default.
        property var values2: []
        property color lineColor2: Theme.c("pink")
        property real scale: 1
        property int length: win.historyLength
        onValuesChanged: requestPaint()
        onValues2Changed: requestPaint()
        onWidthChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const w = width, h = height, v = values;
            // Grid: quarter lines.
            ctx.strokeStyle = Theme.alpha("surface0", 0.7);
            ctx.lineWidth = 1;
            for (let q = 1; q < 4; q++) {
                ctx.beginPath();
                ctx.moveTo(0, Math.round(h * q / 4) + 0.5);
                ctx.lineTo(w, Math.round(h * q / 4) + 0.5);
                ctx.stroke();
            }
            const step = w / (length - 1);
            const k = scale > 0 ? scale : 1;
            const y = val => h - 2 - Math.min(1, val / k) * (h - 4);
            const series = (vals, col) => {
                if (vals.length < 2) return;
                const x0 = w - (vals.length - 1) * step;
                ctx.beginPath();
                ctx.moveTo(x0, h);
                for (let i = 0; i < vals.length; i++) ctx.lineTo(x0 + i * step, y(vals[i]));
                ctx.lineTo(w, h);
                ctx.closePath();
                const grad = ctx.createLinearGradient(0, 0, 0, h);
                grad.addColorStop(0, Qt.rgba(col.r, col.g, col.b, 0.45));
                grad.addColorStop(1, Qt.rgba(col.r, col.g, col.b, 0.03));
                ctx.fillStyle = grad;
                ctx.fill();
                ctx.beginPath();
                for (let i = 0; i < vals.length; i++) {
                    if (i === 0) ctx.moveTo(x0, y(vals[0]));
                    else ctx.lineTo(x0 + i * step, y(vals[i]));
                }
                ctx.strokeStyle = col;
                ctx.lineWidth = 2;
                ctx.stroke();
            };
            series(values, lineColor);
            series(values2, lineColor2);
        }
    }

    component Bar: Rectangle {
        property real value: 0
        property color barColor: Theme.c("teal")
        height: 10
        radius: 5
        color: Theme.alpha("surface0", 0.8)
        Rectangle {
            // Nothing at all for 0, rather than a dot.
            width: parent.value <= 0 ? 0
                 : Math.max(parent.radius * 2, parent.width * Math.min(1, parent.value))
            height: parent.height
            radius: parent.radius
            color: parent.barColor
        }
    }

    component Section: Rectangle {
        default property alias content: inner.data
        property string title: ""
        property string icon: ""
        property color accent: Theme.c("blue")
        property string figure: ""
        // A second figure after the first, in its own colour; gone when empty.
        property string note: ""
        property color noteColor: accent
        radius: 12
        color: Theme.alpha("mantle", 0.9)
        border.width: 1
        border.color: Theme.c("surface0")
        implicitHeight: head.height + inner.implicitHeight + 34

        RowLayout {
            id: head
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            Text { text: icon; color: accent; font.family: Theme.font; font.pixelSize: 18 }
            Text { text: title; color: Theme.c("text"); font.family: Theme.font; font.pixelSize: 16; font.bold: true }
            // The figure takes the rest of the row and is cut short rather
            // than spilling out of a narrow card.
            Text {
                text: figure
                color: accent
                font.family: Theme.font
                font.pixelSize: 16
                font.bold: true
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideLeft
            }
            Text {
                visible: note !== ""
                text: note
                color: noteColor
                font.family: Theme.font
                font.pixelSize: 16
                font.bold: true
                Layout.leftMargin: 6
            }
        }
        ColumnLayout {
            id: inner
            anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom
                      margins: 14; topMargin: 10 }
            spacing: 8
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.alpha("crust", 0.93)

        MouseArea {
            anchors.fill: parent
            onClicked: win.closeRequested()
        }

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: Math.min(1500, parent.width * 0.9)
            height: Math.min(900, parent.height * 0.88)
            radius: 18
            color: Theme.c("base")
            border.width: 2
            border.color: Theme.c("surface0")

            // Clicks on the card stay on it.
            MouseArea { anchors.fill: parent }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 26
                spacing: 26

                // ── fastfetch ────────────────────────────────────────────
                ColumnLayout {
                    Layout.preferredWidth: card.width * 0.36
                    Layout.maximumWidth: card.width * 0.36
                    Layout.fillHeight: true
                    spacing: 6

                    RowLayout {
                        spacing: 18
                        Text {
                            text: win.distroIcon()
                            color: Theme.c("mauve")
                            font.family: Theme.font
                            font.pixelSize: 64
                        }
                        ColumnLayout {
                            spacing: 2
                            Text {
                                text: win.ff.Title ? win.ff.Title.userName + "@" + win.ff.Title.hostName : ""
                                color: Theme.c("mauve")
                                font.family: Theme.font
                                font.pixelSize: 24
                                font.bold: true
                            }
                            Text {
                                text: win.ff.OS ? win.ff.OS.prettyName + (win.ff.Kernel ? "  " + win.ff.Kernel.architecture : "") : ""
                                color: Theme.c("subtext")
                                font.family: Theme.font
                                font.pixelSize: 16
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.topMargin: 10
                        Layout.bottomMargin: 8
                        height: 1
                        color: Theme.c("surface0")
                    }

                    // What does not fit is clipped, so Health always shows.
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        ColumnLayout {
                            width: parent.width
                            spacing: 6

                            Repeater {
                                model: win.rows
                                delegate: RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 12
                                    Text {
                                        text: modelData.icon
                                        color: Theme.c(modelData.color)
                                        font.family: Theme.font
                                        font.pixelSize: 16
                                        Layout.preferredWidth: 22
                                        horizontalAlignment: Text.AlignHCenter
                                    }
                                    Text {
                                        text: modelData.label
                                        color: Theme.c(modelData.color)
                                        font.family: Theme.font
                                        font.pixelSize: 15
                                        font.bold: true
                                        Layout.preferredWidth: 86
                                    }
                                    Text {
                                        text: modelData.value
                                        color: Theme.c("text")
                                        font.family: Theme.font
                                        font.pixelSize: 15
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }
                            }

                            // The palette, as fastfetch ends with.
                            Row {
                                visible: !win.compact
                                Layout.topMargin: 14
                                spacing: 6
                                Repeater {
                                    model: ["red", "peach", "yellow", "green", "teal", "sapphire", "blue", "mauve", "pink", "text"]
                                    delegate: Rectangle {
                                        required property string modelData
                                        width: 28; height: 16; radius: 4
                                        color: Theme.c(modelData)
                                    }
                                }
                            }
                        }
                    }

                    Section {
                        Layout.fillWidth: true
                        Layout.topMargin: 8
                        title: "Health"
                        icon: "\uf21e"
                        accent: !win.healthKnown ? Theme.c("subtext")
                              : win.problems ? Theme.c("yellow") : Theme.c("green")
                        figure: !win.healthKnown ? "" : win.problems ? win.problems + " to look at" : "All good"

                        Repeater {
                            model: win.health
                            delegate: RowLayout {
                                id: hrow
                                required property var modelData
                                readonly property color tint: modelData.level === "bad" ? Theme.c("red")
                                    : modelData.level === "warn" ? Theme.c("yellow") : Theme.c("subtext")
                                Layout.fillWidth: true
                                spacing: 10
                                Text {
                                    text: hrow.modelData.level === "note" ? "\uf05a" : "\uf071"
                                    color: hrow.tint
                                    font.family: Theme.font
                                    font.pixelSize: 13
                                    Layout.preferredWidth: 18
                                    Layout.alignment: Qt.AlignTop
                                    horizontalAlignment: Text.AlignHCenter
                                }
                                Text {
                                    text: hrow.modelData.label
                                    color: hrow.tint
                                    font.family: Theme.font
                                    font.pixelSize: 13
                                    font.bold: true
                                    Layout.preferredWidth: 66
                                    Layout.alignment: Qt.AlignTop
                                }
                                Text {
                                    text: hrow.modelData.label === "Updates" && updatesProc.running
                                          ? "checking\u2026" : hrow.modelData.detail
                                    color: Theme.c("text")
                                    font.family: Theme.font
                                    font.pixelSize: 13
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                        }
                    }
                }

                // ── graphs ───────────────────────────────────────────────
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 16

                    // Its own height, not a share of the column: the
                    // sections in it fill the row, which would otherwise
                    // make the row claim height from the process list.
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: false
                        spacing: 16

                        Section {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            title: "CPU"
                            icon: "\uf4bc"
                            accent: Theme.c("peach")
                            figure: Math.round(win.cpuNow * 100) + "%"
                            note: Sys.hasTemp ? Sys.tempC + "°C" : ""
                            noteColor: Sys.tempCritical ? Theme.c("red") : Theme.c("yellow")

                            Graph {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 110
                                Layout.minimumHeight: 80
                                values: win.cpuHistory
                                lineColor: Theme.c("peach")
                            }
                            // A third of the card has room for two columns with
                            // their labels. Four are wider than it, and push the
                            // graph out with them. Past eight cores, two columns
                            // would be too tall, so it is four of bars alone.
                            GridLayout {
                                id: coreGrid
                                readonly property bool labels: win.cores.length <= 8
                                Layout.fillWidth: true
                                columns: labels ? 2 : 4
                                columnSpacing: 14
                                rowSpacing: 6
                                Repeater {
                                    model: win.cores
                                    delegate: RowLayout {
                                        required property real modelData
                                        required property int index
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Text {
                                            visible: coreGrid.labels
                                            text: "C" + index
                                            color: Theme.c("subtext")
                                            font.family: Theme.font
                                            font.pixelSize: 12
                                            Layout.preferredWidth: 26
                                        }
                                        Bar {
                                            Layout.fillWidth: true
                                            value: modelData
                                            barColor: Theme.c("peach")
                                        }
                                        Text {
                                            visible: coreGrid.labels
                                            text: Math.round(modelData * 100) + "%"
                                            color: Theme.c("text")
                                            font.family: Theme.font
                                            font.pixelSize: 12
                                            Layout.preferredWidth: 38
                                            horizontalAlignment: Text.AlignRight
                                        }
                                    }
                                }
                            }
                        }

                        Section {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            title: "Memory"
                            icon: "\uefc5"
                            accent: Theme.c("mauve")
                            figure: !win.narrow ? win.memText
                                  : win.memTotal > 0 ? Math.round(100 * win.memUsed / win.memTotal) + "%" : ""

                            Graph {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 110
                                Layout.minimumHeight: 80
                                values: win.memHistory
                                lineColor: Theme.c("mauve")
                            }
                            Text {
                                visible: win.narrow
                                text: win.memText
                                color: Theme.c("mauve")
                                font.family: Theme.font
                                font.pixelSize: 12
                                font.bold: true
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                visible: win.swapTotal > 0
                                spacing: 8
                                Text {
                                    text: "Swap"
                                    color: Theme.c("subtext")
                                    font.family: Theme.font
                                    font.pixelSize: 12
                                    Layout.preferredWidth: 40
                                }
                                Bar {
                                    Layout.fillWidth: true
                                    value: win.swapTotal > 0 ? win.swapUsed / win.swapTotal : 0
                                    barColor: Theme.c("mauve")
                                }
                                Text {
                                    text: win.gib(win.swapUsed * 1024) + " / " + win.gib(win.swapTotal * 1024)
                                    color: Theme.c("text")
                                    font.family: Theme.font
                                    font.pixelSize: 12
                                }
                            }
                        }

                        Section {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            title: "Network"
                            icon: "\uf0ec"
                            accent: Theme.c("sapphire")

                            Graph {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 110
                                Layout.minimumHeight: 80
                                values: win.rxHistory
                                lineColor: Theme.c("sapphire")
                                values2: win.txHistory
                                lineColor2: Theme.c("pink")
                                scale: win.netScale

                                // What the top of the graph stands for.
                                Text {
                                    anchors { top: parent.top; left: parent.left }
                                    text: win.rate(win.netScale)
                                    color: Theme.c("subtext")
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 14
                                Text {
                                    text: "\u2193 " + win.rate(win.rxNow)
                                    color: Theme.c("sapphire")
                                    font.family: Theme.font
                                    font.pixelSize: 12
                                    font.bold: true
                                }
                                Text {
                                    text: "\u2191 " + win.rate(win.txNow)
                                    color: Theme.c("pink")
                                    font.family: Theme.font
                                    font.pixelSize: 12
                                    font.bold: true
                                }
                                Item { Layout.fillWidth: true }
                            }
                        }
                    }

                    Section {
                        id: procSection
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        title: "Processes"
                        icon: "\uf0ae"
                        accent: Theme.c("green")
                        figure: win.tasks

                        // Fixed columns, shared by the header and every row, so they line up.
                        // COMMAND takes what is left.
                        readonly property var colX: [0, 74, 180, 350, 424, 510]

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 18
                            Repeater {
                                model: ["PID", "USER", "CPU %", "MEM %", "RES", "COMMAND"]
                                delegate: Text {
                                    required property string modelData
                                    required property int index
                                    x: procSection.colX[index]
                                    text: modelData
                                    color: Theme.c("subtext")
                                    font.family: Theme.font
                                    font.pixelSize: 12
                                    font.bold: true
                                }
                            }
                        }

                        // As many rows as fit; the rest are clipped.
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 60
                            clip: true

                            Column {
                                width: parent.width
                                spacing: 4
                                Repeater {
                                    model: win.procs
                                    delegate: Item {
                                        id: prow
                                        required property var modelData
                                        readonly property real cpu: Number(String(modelData["%CPU"]).replace(",", ".")) || 0
                                        readonly property real mem: Number(String(modelData["%MEM"]).replace(",", ".")) || 0
                                        readonly property var cx: procSection.colX
                                        width: parent.width
                                        height: 20

                                        Text {
                                            x: prow.cx[0]
                                            text: prow.modelData.PID
                                            color: Theme.c("subtext")
                                            font.family: Theme.font; font.pixelSize: 13
                                        }
                                        Text {
                                            x: prow.cx[1]
                                            width: prow.cx[2] - prow.cx[1] - 10
                                            text: prow.modelData.USER
                                            color: prow.modelData.USER === "root" ? Theme.c("red") : Theme.c("blue")
                                            font.family: Theme.font; font.pixelSize: 13
                                            elide: Text.ElideRight
                                        }
                                        Bar {
                                            x: prow.cx[2]
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 110
                                            height: 8
                                            value: prow.cpu / 100
                                            barColor: Theme.c("peach")
                                        }
                                        Text {
                                            x: prow.cx[2] + 116
                                            width: 44
                                            horizontalAlignment: Text.AlignRight
                                            text: prow.cpu.toFixed(1)
                                            color: prow.cpu >= 1 ? Theme.c("peach") : Theme.c("subtext")
                                            font.family: Theme.font; font.pixelSize: 13
                                        }
                                        Text {
                                            x: prow.cx[3]
                                            text: prow.mem.toFixed(1)
                                            color: prow.mem >= 1 ? Theme.c("mauve") : Theme.c("subtext")
                                            font.family: Theme.font; font.pixelSize: 13
                                        }
                                        Text {
                                            x: prow.cx[4]
                                            text: win.kib(prow.modelData.RES)
                                            color: Theme.c("text")
                                            font.family: Theme.font; font.pixelSize: 13
                                        }
                                        Text {
                                            x: prow.cx[5]
                                            width: prow.width - prow.cx[5]
                                            text: prow.modelData.COMMAND
                                            color: Theme.c("text")
                                            font.family: Theme.font; font.pixelSize: 13
                                            font.bold: prow.cpu >= 1
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Section {
                        Layout.fillWidth: true
                        title: "Disks"
                        icon: "\uf0a0"
                        accent: Theme.c("teal")

                        Repeater {
                            model: win.disks
                            delegate: ColumnLayout {
                                required property var modelData
                                readonly property real used: modelData.bytes.total - modelData.bytes.free
                                Layout.fillWidth: true
                                spacing: 4
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: modelData.mountpoint
                                        color: Theme.c("text")
                                        font.family: Theme.font
                                        font.pixelSize: 14
                                        font.bold: true
                                    }
                                    Text {
                                        text: modelData.filesystem
                                        color: Theme.c("subtext")
                                        font.family: Theme.font
                                        font.pixelSize: 12
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: win.gib(used) + " / " + win.gib(modelData.bytes.total)
                                              + "   " + Math.round(100 * used / modelData.bytes.total) + "%"
                                        color: Theme.c("teal")
                                        font.family: Theme.font
                                        font.pixelSize: 13
                                    }
                                }
                                Bar {
                                    Layout.fillWidth: true
                                    value: used / modelData.bytes.total
                                    barColor: value > 0.9 ? Theme.c("red") : Theme.c("teal")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                win.closeRequested();
                event.accepted = true;
            }
        }
    }
}
