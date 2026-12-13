pragma Singleton

// CPU, memory, network, temperature and battery, read by scripts/stats.sh once
// for every bar and for the system overview. Sampling goes on while the overview
// is closed, so that it opens on a few minutes of history.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: sys

    property real cpuLoad: 0            // 0 to 1
    readonly property int cpu: Math.round(100 * cpuLoad)
    property var cores: []              // 0 to 1 per logical CPU
    property real memTotal: 0           // kB, as are the next three
    property real memUsed: 0
    property real swapTotal: 0
    property real swapUsed: 0
    readonly property int memPercent: memTotal > 0 ? Math.round(100 * memUsed / memTotal) : 0
    property real rxRate: 0             // bytes per second
    property real txRate: 0
    property bool hasTemp: false
    property int tempC: 0
    readonly property bool tempCritical: hasTemp && tempC >= 82
    property bool hasBattery: false
    property int battery: 0             // percent
    property string batteryStatus: ""   // Charging, Discharging, Full, Not charging
    property bool onMains: false

    readonly property int historyLength: 120
    property var cpuHistory: []         // oldest first
    property var memHistory: []
    property var rxHistory: []
    property var txHistory: []

    property var lastCpu: ({})          // "cpu", "cpu0" … → { idle, total }
    property var lastNet: null          // { rx, tx, at }

    // Their traffic also crosses a real interface, and would be counted twice.
    readonly property var virtualInterface: /^(lo|veth|docker|br-|virbr|vnet|tun|tap|wg|tailscale|zt)/

    function push(list, v) {
        return list.concat([v]).slice(-historyLength);
    }

    function load(now, key) {
        const a = lastCpu[key], b = now[key];
        if (!a || b.total <= a.total)
            return 0;
        return Math.max(0, Math.min(1, 1 - (b.idle - a.idle) / (b.total - a.total)));
    }

    function parse(text) {
        const cpu = {}, mem = {};
        let rx = 0, tx = 0, temp = false, bat = false, mains = false;
        for (const line of text.split("\n")) {
            const f = line.trim().split(/[\s:]+/);
            if (line.includes(":")) {
                // An interface is its name, 8 receive counters and 8 transmit.
                if (f.length < 17)
                    mem[f[0]] = Number(f[1]);
                else if (!virtualInterface.test(f[0])) {
                    rx += Number(f[1]);
                    tx += Number(f[9]);
                }
            } else if (/^cpu\d*$/.test(f[0])) {
                // Eight fields: the two after them, guest time, are already
                // counted in user and nice.
                const v = f.slice(1, 9).map(Number);
                cpu[f[0]] = { idle: v[3] + v[4], total: v.reduce((a, b) => a + b, 0) };
            } else if (f[0] === "temp") {
                temp = true;
                tempC = Math.round(Number(f[1]) / 1000);
            } else if (f[0] === "bat" && !bat) {
                bat = true;
                battery = Number(f[1]);
                batteryStatus = f.slice(2).join(" ");
            } else if (f[0] === "ac" && f[1] === "1") {
                mains = true;
            }
        }
        hasTemp = temp;
        hasBattery = bat;
        onMains = mains;

        if (lastCpu.cpu) {
            cpuLoad = load(cpu, "cpu");
            cpuHistory = push(cpuHistory, cpuLoad);
            cores = Object.keys(cpu).filter(k => k !== "cpu").map(k => load(cpu, k));
        }
        lastCpu = cpu;

        memTotal = mem.MemTotal;
        memUsed = mem.MemTotal - mem.MemAvailable;
        swapTotal = mem.SwapTotal;
        swapUsed = mem.SwapTotal - mem.SwapFree;
        memHistory = push(memHistory, memUsed / memTotal);

        // The sum goes backwards when an interface goes away: skip that sample.
        const at = Date.now();
        if (lastNet && at > lastNet.at && rx >= lastNet.rx && tx >= lastNet.tx) {
            const seconds = (at - lastNet.at) / 1000;
            rxRate = (rx - lastNet.rx) / seconds;
            txRate = (tx - lastNet.tx) / seconds;
            rxHistory = push(rxHistory, rxRate);
            txHistory = push(txHistory, txRate);
        }
        lastNet = { rx: rx, tx: tx, at: at };
    }

    Process {
        id: statsProc
        command: ["sh", Quickshell.shellPath("scripts/stats.sh")]
        stdout: StdioCollector {
            onStreamFinished: if (text !== "") sys.parse(text)
        }
    }

    Timer {
        interval: Settings.systemOpen ? 1000 : 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: statsProc.running = true
    }
}
