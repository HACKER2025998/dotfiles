import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

// System dashboard (SUPER+I): who/where you are, the machine, CPU, memory,
// storage, displays and network, with live usage. Toggle: qs ipc call sysinfo toggle
GlassPanel {
    id: panel

    readonly property color cpuColor: "#64d2ff"
    readonly property color memColor: "#a6e3a1"
    readonly property color swapColor: "#f9e2af"
    readonly property color diskColor: "#cba6f7"
    readonly property color netColor: "#89b4fa"
    readonly property color batColor: "#94e2d5"
    readonly property color archBlue: "#1793d1"

    property var info: ({})
    property var disks: []
    property var mounts: []
    property var displays: []
    property var gpus: []
    property date now: new Date()

    cardWidth: 1000
    cardHeight: 664
    cardRadius: 26
    contentMargin: 22
    dimOpacity: 0.4
    cardColor: Theme.cardTint(0.8)
    focusItem: keys

    onOpenChanged: SysMon.watchers += open ? 1 : -1
    onOpened: { infoProc.running = true; now = new Date() }

    function v(k, fallback) { return info[k] !== undefined && info[k] !== "" ? info[k] : (fallback === undefined ? "—" : fallback) }

    function parse(text) {
        var o = {}, d = [], m = [], s = [], g = []
        var lines = text.split("\n")
        for (var i = 0; i < lines.length; i++) {
            var eq = lines[i].indexOf("=")
            if (eq < 0) continue
            var k = lines[i].slice(0, eq), val = lines[i].slice(eq + 1).trim()
            if (k === "disk") { var p = val.split("|"); if (p[0].indexOf("zram") !== 0) d.push({ name: p[0], model: p[1], size: p[2] }) }
            else if (k === "mount") { var q = val.split("|"); m.push({ path: q[0], size: Number(q[1]), used: Number(q[2]), dev: q[3] }) }
            else if (k === "display") {
                var r = val.split("|")
                var inch = Math.sqrt(r[6] * r[6] + r[7] * r[7]) / 25.4
                var ppi = inch > 0 ? Math.round(Math.sqrt(r[2] * r[2] + r[3] * r[3]) / inch) : 0
                var gcd = (a, b) => b ? gcd(b, a % b) : a
                var gd = gcd(Number(r[2]), Number(r[3])) || 1
                var aspect = (r[2] / gd) + ":" + (r[3] / gd)
                if (aspect === "8:5") aspect = "16:10"
                s.push({ name: r[0], model: r[1], w: r[2], h: r[3], hz: Math.round(Number(r[4])), scale: Number(r[5]), inch: inch > 0 ? inch.toFixed(1) + "\"" : "", ppi: ppi, aspect: aspect })
            }
            else if (k === "gpu") {
                var br = val.match(/\[([^\]]+)\]\s*$/)
                var vendor = val.split(" ")[0].replace("Advanced", "AMD")
                g.push(br ? vendor + " " + br[1] : val.replace(/Corporation |Advanced Micro Devices, Inc\. |\[AMD\/ATI\] /g, ""))
            }
            else o[k] = val
        }
        info = o; disks = d; mounts = m; displays = s; gpus = g
    }

    function prettyCpu(name) {
        return (name || "").replace(/\(R\)|\(TM\)|CPU|Processor/g, "").replace(/^\d+(th|st|nd|rd) Gen /, "")
            .replace(/@.*$/, "").replace(/\s+/g, " ").trim()
    }
    function prettyVendor(s) {
        if (!s) return ""
        var known = { LENOVO: "Lenovo", "ASUSTeK COMPUTER INC.": "ASUS", "Dell Inc.": "Dell", HP: "HP", "Micro-Star International Co., Ltd.": "MSI", "Acer": "Acer" }
        return known[s] || s.charAt(0) + s.slice(1).toLowerCase()
    }
    function gb(bytes) { return bytes >= 1e12 ? (bytes / 1e12).toFixed(2) + " TB" : (bytes / 1e9).toFixed(bytes >= 1e11 ? 0 : 1) + " GB" }

    Component.onCompleted: infoProc.running = true

    Process {
        id: infoProc
        command: ["bash", Quickshell.shellDir + "/scripts/sysinfo.sh"]
        stdout: StdioCollector { onStreamFinished: panel.parse(this.text) }
    }

    Timer { interval: 1000; running: panel.open; repeat: true; onTriggered: panel.now = new Date() }

    IpcHandler {
        target: "sysinfo"
        function toggle() { panel.toggle() }
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: event => { if (event.key === Qt.Key_Escape || event.key === Qt.Key_I) { panel.close(); event.accepted = true } }
    }

    // ---- reusable bits -------------------------------------------------------
    component Card: Rectangle {
        id: c
        property string title
        property string icon
        property color accent: panel.walAccent
        property string badge: ""
        default property alias body: inner.data
        radius: 18
        clip: true
        color: Qt.rgba(1, 1, 1, 0.04)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.06)
        // accent glow in the corner
        Rectangle {
            width: 140; height: 140; radius: 70
            x: -50; y: -60
            color: Qt.rgba(c.accent.r, c.accent.g, c.accent.b, 0.07)
        }
        RowLayout {
            id: head
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            spacing: 9
            Rectangle {
                Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 8
                color: Qt.rgba(c.accent.r, c.accent.g, c.accent.b, 0.16)
                GlassLabel { anchors.centerIn: parent; text: c.icon; color: c.accent; font.pixelSize: 14 }
            }
            GlassLabel { text: c.title; color: panel.walForeground; font.pixelSize: 13; font.bold: true; font.letterSpacing: 0.4 }
            Item { Layout.fillWidth: true }
            Rectangle {
                visible: c.badge !== ""
                Layout.preferredHeight: 20
                Layout.preferredWidth: badgeText.implicitWidth + 16
                radius: 10
                color: Qt.rgba(c.accent.r, c.accent.g, c.accent.b, 0.14)
                border.width: 1
                border.color: Qt.rgba(c.accent.r, c.accent.g, c.accent.b, 0.3)
                GlassLabel { id: badgeText; anchors.centerIn: parent; text: c.badge; color: c.accent; font.pixelSize: 10; font.bold: true }
            }
        }
        Item {
            id: inner
            anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom; margins: 14; topMargin: 12 }
        }
    }

    component KV: RowLayout {
        property string k
        property string val
        property color valColor: panel.walForeground
        Layout.fillWidth: true
        spacing: 10
        GlassLabel { text: parent.k; color: panel.walMuted; font.pixelSize: 12 }
        GlassLabel {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            text: parent.val; color: parent.valColor; font.pixelSize: 12
            elide: Text.ElideMiddle
        }
    }

    component Chip: Rectangle {
        property string icon
        property string text
        implicitHeight: 26
        implicitWidth: chipRow.implicitWidth + 20
        radius: 13
        color: Qt.rgba(1, 1, 1, 0.05)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.07)
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 6
            GlassLabel { text: parent.parent.icon; color: panel.walAccent; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
            GlassLabel { text: parent.parent.text; color: panel.walForeground; font.pixelSize: 11; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    // ---- layout ----------------------------------------------------------------
    ColumnLayout {
        anchors.fill: parent
        spacing: 16

        // Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 18

            Item {
                Layout.preferredWidth: 84
                Layout.preferredHeight: 84
                Rectangle {
                    anchors.centerIn: parent
                    width: 104; height: 104; radius: 52
                    color: Qt.rgba(0.09, 0.58, 0.82, 0.10)
                }
                Rectangle {
                    anchors.fill: parent
                    radius: 24
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.rgba(0.09, 0.58, 0.82, 0.38) }
                        GradientStop { position: 1; color: Qt.rgba(0.09, 0.58, 0.82, 0.06) }
                    }
                    border.width: 1
                    border.color: Qt.rgba(0.09, 0.58, 0.82, 0.55)
                    GlassLabel { anchors.centerIn: parent; anchors.horizontalCenterOffset: -2; text: ""; color: panel.archBlue; font.pixelSize: 48 }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Row {
                    spacing: 0
                    GlassLabel { text: panel.v("user", ""); color: panel.archBlue; font.pixelSize: 26; font.bold: true }
                    GlassLabel { text: "@"; color: panel.walMuted; font.pixelSize: 26 }
                    GlassLabel { text: panel.v("host", ""); color: panel.walForeground; font.pixelSize: 26; font.bold: true }
                }
                GlassLabel {
                    text: panel.v("os", "Linux") + "  ·  " + panel.v("arch", "") + "  ·  Linux " + panel.v("kernel", "")
                    color: panel.walMuted; font.pixelSize: 13
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Chip { icon: "\u{F051F}"; text: "up " + SysMon.duration(SysMon.uptime) }
                    Chip { icon: "\u{F03D7}"; text: panel.v("packages", "?") + " pkgs" + (panel.v("flatpaks", "0") !== "0" ? " · " + panel.v("flatpaks") + " flatpak" : "") }
                    Chip { icon: "\u{F05AF}"; text: panel.v("wm", "Hyprland") }
                    Chip { icon: "\u{F018D}"; text: panel.v("shell", "") + " · " + panel.v("term", "") }
                    Chip { icon: "\u{F0E2D}"; text: Theme.name }
                }
            }

            ColumnLayout {
                Layout.alignment: Qt.AlignTop
                spacing: 0
                GlassLabel {
                    Layout.alignment: Qt.AlignRight
                    text: Qt.formatTime(panel.now, "HH:mm")
                    color: panel.walForeground; font.pixelSize: 40; font.bold: true
                }
                GlassLabel {
                    Layout.alignment: Qt.AlignRight
                    text: Qt.formatDate(panel.now, "dddd d MMMM")
                    color: panel.walMuted; font.pixelSize: 12
                }
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(1, 1, 1, 0.07) }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 3
            rowSpacing: 12
            columnSpacing: 12
            uniformCellWidths: true
            uniformCellHeights: true

            // Processor ---------------------------------------------------------
            Card {
                Layout.fillWidth: true; Layout.fillHeight: true
                title: "Processor"; icon: "\u{F061A}"; accent: panel.cpuColor
                badge: panel.v("cpugen", "")
                ColumnLayout {
                    anchors.fill: parent
                    spacing: 8
                    GlassLabel {
                        Layout.fillWidth: true
                        text: panel.prettyCpu(panel.v("cpu", ""))
                        color: panel.walForeground; font.pixelSize: 15; font.bold: true; elide: Text.ElideRight
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        SysRing {
                            Layout.preferredWidth: 76; Layout.preferredHeight: 76
                            value: SysMon.cpu; color: panel.cpuColor; thickness: 7
                            textColor: panel.walForeground; captionColor: panel.walMuted; caption: "LOAD"
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            KV { k: "Cores"; val: panel.v("cores") + " · " + panel.v("threads") + " threads" }
                            KV { k: "Clock"; val: SysMon.freqGHz.toFixed(2) + " / " + panel.v("maxghz") + " GHz" }
                            KV { k: "Temp"; val: SysMon.temp > 0 ? Math.round(SysMon.temp) + " °C" : "n/a"; valColor: SysMon.temp >= 85 ? panel.walRed : SysMon.temp >= 70 ? panel.swapColor : panel.walForeground }
                            KV { k: "L3"; val: panel.v("cache").replace(/ \(.*\)/, "") }
                        }
                    }
                    SysSpark { Layout.fillWidth: true; Layout.fillHeight: true; Layout.minimumHeight: 22; values: SysMon.cpuHistory; color: panel.cpuColor }
                }
            }

            // Memory ------------------------------------------------------------
            Card {
                Layout.fillWidth: true; Layout.fillHeight: true
                title: "Memory"; icon: "\u{F035B}"; accent: panel.memColor
                badge: SysMon.memTotal > 0 ? Math.round(SysMon.memTotal / 1073741824) + " GB" : ""
                ColumnLayout {
                    anchors.fill: parent
                    spacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 22
                        ColumnLayout {
                            spacing: 4
                            SysRing {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 84; Layout.preferredHeight: 84
                                value: SysMon.mem; color: panel.memColor; thickness: 8
                                textColor: panel.walForeground; captionColor: panel.walMuted; caption: "RAM"
                            }
                            GlassLabel { Layout.alignment: Qt.AlignHCenter; text: SysMon.gib(SysMon.memUsed) + " / " + SysMon.gib(SysMon.memTotal); color: panel.walMuted; font.pixelSize: 11 }
                        }
                        ColumnLayout {
                            spacing: 4
                            SysRing {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 84; Layout.preferredHeight: 84
                                value: SysMon.swap; color: panel.swapColor; thickness: 8
                                textColor: panel.walForeground; captionColor: panel.walMuted; caption: "SWAP"
                            }
                            GlassLabel { Layout.alignment: Qt.AlignHCenter; text: SysMon.gib(SysMon.swapUsed) + " / " + SysMon.gib(SysMon.swapTotal); color: panel.walMuted; font.pixelSize: 11 }
                        }
                    }
                    SysSpark { Layout.fillWidth: true; Layout.fillHeight: true; Layout.minimumHeight: 22; values: SysMon.memHistory; color: panel.memColor }
                }
            }

            // Machine -----------------------------------------------------------
            Card {
                Layout.fillWidth: true; Layout.fillHeight: true
                title: "Machine"; icon: panel.v("chassis", "") === "Laptop" ? "\u{F0322}" : "\u{F07C0}"; accent: panel.walAccent
                badge: panel.v("chassis", "")
                ColumnLayout {
                    anchors.fill: parent
                    spacing: 5
                    GlassLabel {
                        Layout.fillWidth: true
                        text: panel.prettyVendor(panel.v("vendor", "")) + " " + panel.v("family", "").replace(new RegExp("^" + panel.prettyVendor(panel.v("vendor", "")) + " ", "i"), "")
                        color: panel.walForeground; font.pixelSize: 15; font.bold: true; elide: Text.ElideRight
                    }
                    KV { k: "Model"; val: panel.v("product") }
                    KV { k: "Board"; val: panel.v("board") }
                    KV { k: "BIOS"; val: panel.v("bios") }
                    KV { k: "Graphics"; val: panel.gpus.length ? panel.gpus[0] : "—" }
                    Item { Layout.fillHeight: true }
                    // Battery strip
                    RowLayout {
                        Layout.fillWidth: true
                        visible: panel.v("battery", "") !== ""
                        readonly property var b: panel.v("battery", "").split("|")
                        spacing: 8
                        GlassLabel { text: (parent.b[1] === "Charging" ? "\u{F0084}" : "\u{F0079}"); color: panel.batColor; font.pixelSize: 15 }
                        SysBar { Layout.fillWidth: true; value: Number(parent.b[0]) || 0; fill: panel.batColor }
                        GlassLabel { text: (parent.b[0] || "?") + "%"; color: panel.walForeground; font.pixelSize: 12; font.bold: true }
                        GlassLabel { text: parent.b[2] ? "health " + Math.min(100, Number(parent.b[2])) + "%" : ""; color: panel.walMuted; font.pixelSize: 11 }
                    }
                }
            }

            // Storage -----------------------------------------------------------
            Card {
                Layout.fillWidth: true; Layout.fillHeight: true
                title: "Storage"; icon: "\u{F02CA}"; accent: panel.diskColor
                badge: panel.mounts.length ? panel.gb(panel.mounts[0].size - panel.mounts[0].used) + " free" : ""
                ColumnLayout {
                    anchors.fill: parent
                    spacing: 8
                    Repeater {
                        model: panel.disks
                        ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 1
                            GlassLabel { Layout.fillWidth: true; text: modelData.model || modelData.name; color: panel.walForeground; font.pixelSize: 14; font.bold: true; elide: Text.ElideRight }
                            GlassLabel { text: (modelData.name.indexOf("nvme") === 0 ? "NVMe SSD" : modelData.name.indexOf("mmc") === 0 ? "eMMC" : "Disk") + "  ·  " + modelData.size.replace("G", " GB").replace("T", " TB") + "  ·  /dev/" + modelData.name; color: panel.walMuted; font.pixelSize: 11 }
                        }
                    }
                    Repeater {
                        model: panel.mounts
                        ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 4
                            RowLayout {
                                Layout.fillWidth: true
                                GlassLabel { text: modelData.path; color: panel.walForeground; font.pixelSize: 12; font.bold: true }
                                GlassLabel { text: modelData.dev.replace("/dev/", ""); color: panel.walMuted; font.pixelSize: 11 }
                                Item { Layout.fillWidth: true }
                                GlassLabel { text: panel.gb(modelData.used) + " / " + panel.gb(modelData.size); color: panel.walMuted; font.pixelSize: 11 }
                            }
                            SysBar { Layout.fillWidth: true; value: modelData.size > 0 ? modelData.used / modelData.size * 100 : 0; fill: panel.diskColor }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
            }

            // Display -----------------------------------------------------------
            Card {
                Layout.fillWidth: true; Layout.fillHeight: true
                title: "Display"; icon: "\u{F0379}"; accent: panel.cpuColor
                badge: panel.displays.length > 1 ? panel.displays.length + " screens" : (panel.displays.length ? panel.displays[0].hz + " Hz" : "")
                ColumnLayout {
                    anchors.fill: parent
                    spacing: 10
                    Repeater {
                        model: panel.displays
                        RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 12
                            // little screen glyph sized to the aspect ratio
                            Rectangle {
                                Layout.preferredWidth: 58
                                Layout.preferredHeight: 58 * Number(modelData.h) / Math.max(1, Number(modelData.w))
                                radius: 5
                                color: Qt.rgba(panel.cpuColor.r, panel.cpuColor.g, panel.cpuColor.b, 0.1)
                                border.width: 1.5
                                border.color: Qt.rgba(panel.cpuColor.r, panel.cpuColor.g, panel.cpuColor.b, 0.6)
                                GlassLabel { anchors.centerIn: parent; text: modelData.inch; color: panel.cpuColor; font.pixelSize: 11; font.bold: true }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                GlassLabel { text: modelData.w + " × " + modelData.h; color: panel.walForeground; font.pixelSize: 15; font.bold: true }
                                GlassLabel { text: modelData.hz + " Hz  ·  scale " + modelData.scale; color: panel.walMuted; font.pixelSize: 11 }
                                GlassLabel { Layout.fillWidth: true; text: modelData.name + "  ·  " + modelData.model; color: panel.walMuted; font.pixelSize: 11; elide: Text.ElideRight }
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                    KV { k: "Aspect"; val: panel.displays.length ? panel.displays[0].aspect : "—" }
                    KV { k: "Density"; val: panel.displays.length && panel.displays[0].ppi ? panel.displays[0].ppi + " PPI" : "—" }
                    KV { k: "GPU"; val: panel.gpus.join("  +  ") || "—" }
                }
            }

            // Network -----------------------------------------------------------
            Card {
                Layout.fillWidth: true; Layout.fillHeight: true
                title: "Network"; icon: panel.v("ssid", "") !== "" ? "\u{F05A9}" : "\u{F0200}"; accent: panel.netColor
                badge: panel.v("ssid", "") !== "" ? "Wi-Fi" : (panel.v("iface", "") !== "" ? "Ethernet" : "Offline")
                ColumnLayout {
                    anchors.fill: parent
                    spacing: 5
                    GlassLabel {
                        Layout.fillWidth: true
                        text: panel.v("ssid", panel.v("iface", "Not connected"))
                        color: panel.walForeground; font.pixelSize: 15; font.bold: true; elide: Text.ElideRight
                    }
                    KV { k: "Local IP"; val: panel.v("ip"); valColor: panel.netColor }
                    KV { k: "Gateway"; val: panel.v("gateway") }
                    KV { k: "DNS"; val: panel.v("dns") }
                    KV { k: "Interface"; val: panel.v("iface") }
                    KV { k: "MAC"; val: panel.v("mac") }
                    Item { Layout.fillHeight: true }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        GlassLabel { text: "\u{F01DA} " + SysMon.rate(SysMon.downRate); color: panel.walForeground; font.pixelSize: 11 }
                        GlassLabel { text: "\u{F0552} " + SysMon.rate(SysMon.upRate); color: panel.walForeground; font.pixelSize: 11 }
                        SysSpark { Layout.fillWidth: true; Layout.preferredHeight: 18; values: SysMon.netHistory; max: 0; color: panel.netColor; lineWidth: 1.2 }
                    }
                }
            }
        }

        GlassLabel {
            Layout.alignment: Qt.AlignHCenter
            text: "Esc  ·  close        right screen edge  ·  live stats"
            color: panel.walMuted; opacity: 0.6; font.pixelSize: 11
        }
    }
}
