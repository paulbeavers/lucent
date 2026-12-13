// What fastfetch says about the machine, in its order and with its palette.

import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: facts

    // Leaves out the least useful facts, and memory, which has its own graph.
    property bool compact: false

    readonly property var f: SystemInfo.facts

    // On its own, so that only a new minute rebuilds the rows.
    property string uptime: ""

    function updateUptime() {
        if (!f.Uptime)
            return;
        const minutes = Math.floor((f.Uptime.uptime + Date.now() - SystemInfo.factsAt) / 60000);
        const d = Math.floor(minutes / 1440), h = Math.floor(minutes / 60) % 24;
        uptime = (d ? d + "d " : "") + (d || h ? h + "h " : "") + minutes % 60 + "m";
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: facts.updateUptime()
    }

    readonly property string distroIcon: {
        const os = f.OS || {};
        const ids = os.id + " " + os.idLike;
        return /arch/.test(ids) ? "" : /fedora/.test(ids) ? ""
             : /ubuntu|debian/.test(ids) ? "" : "";
    }

    readonly property var rows: {
        const r = [];
        const add = (icon, color, label, value) => { if (value) r.push({ icon, color, label, value }); };
        if (f.Host) add("", "blue", "Host", f.Host.name + (f.Host.vendor ? "  (" + f.Host.vendor + ")" : ""));
        if (f.Kernel) add("", "sapphire", "Kernel", f.Kernel.release);
        add("", "teal", "Uptime", uptime);
        if (f.Packages)
            add("", "green", "Packages", Object.keys(f.Packages)
                .filter(k => k !== "all" && f.Packages[k] > 0)
                .map(k => f.Packages[k] + " (" + k + ")").join(", "));
        if (f.Shell) add("", "yellow", "Shell", f.Shell.prettyName + " " + (f.Shell.version || ""));
        if (f.Display) add("", "peach", "Display", f.Display.map(d =>
            d.output.width + "x" + d.output.height + " @ " + Math.round(d.output.refreshRate) + " Hz"
            + (d.scaled && d.scaled.width !== d.output.width ? "  (as " + d.scaled.width + "x" + d.scaled.height + ")" : "")).join(", "));
        if (f.WM) add("", "mauve", "WM", f.WM.prettyName + " " + (f.WM.version || "") + " (" + f.WM.protocolName + ")");
        if (f.Theme) add("", "pink", "Theme", f.Theme.theme2 || f.Theme.theme1);
        if (f.Icons && !compact) add("", "pink", "Icons", f.Icons.icons2 || f.Icons.icons1);
        if (f.Font && !compact) add("", "lavender", "Font", f.Font.display);
        if (f.Cursor && !compact) add("", "lavender", "Cursor", f.Cursor.theme + (f.Cursor.size ? " (" + f.Cursor.size + "px)" : ""));
        if (f.CPU) add("", "peach", "CPU", f.CPU.cpu + "  (" + f.CPU.cores.logical + ")"
                       + (f.CPU.frequency && f.CPU.frequency.max ? " @ " + (f.CPU.frequency.max / 1000).toFixed(2) + " GHz" : ""));
        if (f.GPU) add("", "red", "GPU", f.GPU.map(g => (g.vendor ? g.vendor + " " : "") + g.name).join(", "));
        if (f.Memory && !compact) add("", "mauve", "Memory", SystemInfo.gib(f.Memory.used) + " / " + SystemInfo.gib(f.Memory.total));
        if (f.LocalIp) add("", "blue", "Local IP", f.LocalIp.map(i => i.ipv4 + " (" + i.name + ")").join(", "));
        if (f.Battery) add("", "green", "Battery", f.Battery.map(b => Math.round(b.capacity) + "% " + (b.status || "")).join(", "));
        return r;
    }

    spacing: 6

    RowLayout {
        spacing: 18
        Label { text: facts.distroIcon; color: Theme.c("mauve"); font.pixelSize: 64 }
        ColumnLayout {
            spacing: 2
            Label {
                text: facts.f.Title ? facts.f.Title.userName + "@" + facts.f.Title.hostName : ""
                color: Theme.c("mauve")
                font.pixelSize: 24
                font.bold: true
            }
            Label {
                text: facts.f.OS ? facts.f.OS.prettyName + (facts.f.Kernel ? "  " + facts.f.Kernel.architecture : "") : ""
                color: Theme.c("subtext")
                font.pixelSize: 16
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: 10
        Layout.bottomMargin: 8
        implicitHeight: 1
        color: Theme.c("surface0")
    }

    // What does not fit is clipped, so that Health below always shows.
    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true

        ColumnLayout {
            width: parent.width
            spacing: 6

            Repeater {
                model: facts.rows
                delegate: RowLayout {
                    id: row
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 12

                    Label {
                        text: row.modelData.icon
                        color: Theme.c(row.modelData.color)
                        font.pixelSize: 16
                        Layout.preferredWidth: 22
                        horizontalAlignment: Text.AlignHCenter
                    }
                    Label {
                        text: row.modelData.label
                        color: Theme.c(row.modelData.color)
                        font.pixelSize: 15
                        font.bold: true
                        Layout.preferredWidth: 86
                    }
                    Label {
                        text: row.modelData.value
                        font.pixelSize: 15
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            Row {
                visible: !facts.compact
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
}
