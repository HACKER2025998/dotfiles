import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

// Live system stats that slide out when the pointer touches the right edge of
// the screen (like the island does at the top). Leaving the card closes it.
PanelWindow {
    id: edge

    required property var modelData
    screen: modelData

    readonly property color cpuColor: "#64d2ff"
    readonly property color memColor: "#a6e3a1"
    readonly property color swapColor: "#f9e2af"
    readonly property color netColor: "#cba6f7"
    readonly property color archBlue: "#1793d1"
    readonly property color fg: Theme.foreground
    readonly property color muted: Theme.muted
    readonly property color surface: Qt.rgba(1, 1, 1, 0.045)

    readonly property var hyprMonitor: Hyprland.monitorFor(modelData)
    readonly property bool fullscreen: !!(hyprMonitor && hyprMonitor.activeWorkspace && hyprMonitor.activeWorkspace.hasFullscreen)

    property bool open: false
    // Opened from the keyboard / IPC: stays until the pointer passes over it and leaves.
    property bool pinned: false
    function toggle() { pinned = !open; open = !open }
    onOpenChanged: {
        SysMon.watchers += open ? 1 : -1
        // If the pointer never reaches the card, close after a grace period.
        if (open) { closeTimer.interval = 1200; closeTimer.restart() }
    }

    property string kernel: ""
    property string host: ""

    anchors { top: true; bottom: true; right: true }
    implicitWidth: card.width + 40
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-glass"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Closed: only a 2 px strip at the edge takes the pointer. Open: the card.
    mask: Region { item: edge.open ? zone : (edge.fullscreen ? null : trigger) }

    Process {
        running: true
        command: ["sh", "-c", "uname -r; cat /proc/sys/kernel/hostname"]
        stdout: StdioCollector {
            onStreamFinished: {
                var l = this.text.trim().split("\n")
                edge.kernel = l[0] || ""
                edge.host = l[1] || ""
            }
        }
    }

    Timer { id: openTimer; interval: 160; onTriggered: edge.open = true }
    Timer { id: closeTimer; interval: 900; onTriggered: if (!zoneHover.hovered && !edge.pinned) edge.open = false }

    Item {
        id: trigger
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 2
        height: parent.height * 0.62
        HoverHandler {
            onHoveredChanged: hovered ? openTimer.restart() : openTimer.stop()
        }
    }

    // Soft glow along the edge while the panel is closing / opening.
    Rectangle {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: trigger.height * 0.5
        radius: 2
        color: edge.cpuColor
        opacity: openTimer.running ? 0.8 : 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
    }

    // The card plus the gap to the screen edge: while the pointer is anywhere in
    // here the panel stays; leaving it closes the panel.
    Item {
        id: zone
        x: card.x
        y: card.y
        width: edge.implicitWidth - card.x
        height: card.height
        HoverHandler {
            id: zoneHover
            onHoveredChanged: {
                if (hovered) closeTimer.stop()
                else { edge.pinned = false; closeTimer.interval = 350; closeTimer.restart() }
            }
        }
    }

    Rectangle {
        id: card
        width: 316
        height: content.implicitHeight + 36
        anchors.verticalCenter: parent.verticalCenter
        x: edge.open ? edge.implicitWidth - width - 14 : edge.implicitWidth + 8
        Behavior on x { NumberAnimation { duration: edge.open ? 420 : 260; easing.type: edge.open ? Easing.OutBack : Easing.InCubic; easing.overshoot: 0.9 } }
        opacity: edge.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: edge.open ? 220 : 240 } }
        visible: opacity > 0
        radius: 22
        color: Theme.cardTint(0.78)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.1)


        ColumnLayout {
            id: content
            anchors.fill: parent
            anchors.margins: 18
            spacing: 14

            // Header: Arch logo, distro, kernel, uptime
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Rectangle {
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 42
                    radius: 13
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.rgba(0.09, 0.58, 0.82, 0.32) }
                        GradientStop { position: 1; color: Qt.rgba(0.09, 0.58, 0.82, 0.08) }
                    }
                    border.width: 1
                    border.color: Qt.rgba(0.09, 0.58, 0.82, 0.45)
                    GlassLabel { anchors.centerIn: parent; anchors.horizontalCenterOffset: -1; text: ""; color: edge.archBlue; font.pixelSize: 24 }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    GlassLabel { text: "Arch Linux"; color: edge.fg; font.pixelSize: 15; font.bold: true }
                    GlassLabel { Layout.fillWidth: true; text: edge.kernel; color: edge.muted; font.pixelSize: 11; elide: Text.ElideRight }
                }
                ColumnLayout {
                    spacing: 1
                    GlassLabel { Layout.alignment: Qt.AlignRight; text: "\u{F051F} " + SysMon.duration(SysMon.uptime); color: edge.fg; font.pixelSize: 11 }
                    GlassLabel { Layout.alignment: Qt.AlignRight; text: edge.host; color: edge.muted; font.pixelSize: 10 }
                }
            }

            // CPU
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: cpuCol.implicitHeight + 24
                radius: 16
                color: edge.surface
                ColumnLayout {
                    id: cpuCol
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 14
                        SysRing {
                            Layout.preferredWidth: 78
                            Layout.preferredHeight: 78
                            value: SysMon.cpu
                            color: edge.cpuColor
                            caption: "CPU"
                            textColor: edge.fg
                            captionColor: edge.muted
                            thickness: 7
                        }
                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            rowSpacing: 5
                            columnSpacing: 8
                            GlassLabel { text: "\u{F04C5}"; color: edge.cpuColor; font.pixelSize: 13 }
                            GlassLabel { Layout.fillWidth: true; text: SysMon.freqGHz.toFixed(2) + " GHz"; color: edge.fg; font.pixelSize: 12 }
                            GlassLabel { text: "\u{F050F}"; color: SysMon.temp >= 85 ? Theme.red : SysMon.temp >= 70 ? edge.swapColor : edge.cpuColor; font.pixelSize: 13 }
                            GlassLabel { text: SysMon.temp > 0 ? Math.round(SysMon.temp) + " °C" : "n/a"; color: edge.fg; font.pixelSize: 12 }
                            GlassLabel { text: "\u{F0A9E}"; color: edge.cpuColor; font.pixelSize: 13 }
                            GlassLabel { Layout.fillWidth: true; text: SysMon.load; color: edge.fg; font.pixelSize: 11; elide: Text.ElideRight }
                        }
                    }
                    SysSpark {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        values: SysMon.cpuHistory
                        color: edge.cpuColor
                    }
                    // One bar per logical CPU
                    Row {
                        id: coreRow
                        Layout.fillWidth: true
                        Layout.preferredHeight: 26
                        spacing: 3
                        readonly property int n: Math.max(1, SysMon.cores.length)
                        Repeater {
                            model: SysMon.cores.length
                            Rectangle {
                                required property int index
                                width: (coreRow.width - coreRow.spacing * (coreRow.n - 1)) / coreRow.n
                                height: coreRow.height
                                radius: 3
                                color: Qt.rgba(1, 1, 1, 0.06)
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    width: parent.width
                                    radius: 3
                                    height: Math.max(2, parent.height * (SysMon.cores[parent.index] || 0) / 100)
                                    Behavior on height { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
                                    color: Qt.rgba(edge.cpuColor.r, edge.cpuColor.g, edge.cpuColor.b, 0.35 + 0.65 * (SysMon.cores[parent.index] || 0) / 100)
                                }
                            }
                        }
                    }
                }
            }

            // Memory
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: memCol.implicitHeight + 24
                radius: 16
                color: edge.surface
                ColumnLayout {
                    id: memCol
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        GlassLabel { text: "\u{F035B}  Memory"; color: edge.fg; font.pixelSize: 13; font.bold: true }
                        Item { Layout.fillWidth: true }
                        GlassLabel { text: Math.round(SysMon.mem) + "%"; color: edge.memColor; font.pixelSize: 13; font.bold: true }
                    }
                    SysBar { Layout.fillWidth: true; value: SysMon.mem; fill: edge.memColor }
                    RowLayout {
                        Layout.fillWidth: true
                        GlassLabel { text: SysMon.gib(SysMon.memUsed) + " / " + SysMon.gib(SysMon.memTotal); color: edge.muted; font.pixelSize: 11 }
                        Item { Layout.fillWidth: true }
                        GlassLabel { text: "cache " + SysMon.gib(SysMon.memCached); color: edge.muted; font.pixelSize: 11 }
                    }
                    SysSpark {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        values: SysMon.memHistory
                        color: edge.memColor
                    }
                }
            }

            // Swap
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: swapCol.implicitHeight + 24
                radius: 16
                color: edge.surface
                ColumnLayout {
                    id: swapCol
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        GlassLabel { text: "\u{F04E1}  Swap"; color: edge.fg; font.pixelSize: 13; font.bold: true }
                        Item { Layout.fillWidth: true }
                        GlassLabel { text: SysMon.swapTotal > 0 ? Math.round(SysMon.swap) + "%" : "off"; color: edge.swapColor; font.pixelSize: 13; font.bold: true }
                    }
                    SysBar { Layout.fillWidth: true; value: SysMon.swap; fill: edge.swapColor }
                    Repeater {
                        model: SysMon.swaps
                        RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            GlassLabel {
                                text: (modelData.name.indexOf("zram") >= 0 ? "\u{F0E70} zram" : "\u{F0214} " + modelData.name.split("/").pop())
                                color: edge.muted; font.pixelSize: 11
                            }
                            Item { Layout.fillWidth: true }
                            GlassLabel { text: SysMon.gib(modelData.used) + " / " + SysMon.gib(modelData.size); color: edge.muted; font.pixelSize: 11 }
                        }
                    }
                }
            }

            // Network throughput
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                GlassLabel { text: "\u{F01DA} " + SysMon.rate(SysMon.downRate); color: edge.fg; font.pixelSize: 11 }
                GlassLabel { text: "\u{F0552} " + SysMon.rate(SysMon.upRate); color: edge.fg; font.pixelSize: 11 }
                SysSpark {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 18
                    values: SysMon.netHistory
                    max: 0
                    color: edge.netColor
                    lineWidth: 1.2
                }
            }

            GlassLabel {
                Layout.alignment: Qt.AlignHCenter
                text: "SUPER + I  ·  full dashboard"
                color: edge.muted
                opacity: 0.7
                font.pixelSize: 10
            }
        }
    }

}
