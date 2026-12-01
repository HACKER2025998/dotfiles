import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

// Left-edge twin of EdgeSysPanel: touch the left edge of the screen and a card
// slides out listing every workspace in use and the windows open on it, so you
// can see where an app lives (SUPER + N) without scrolling through workspaces.
// Live while open (Hyprland events). Click a workspace or a window to go there.
// Keyboard / IPC: qs ipc call wsedge toggle
PanelWindow {
    id: edge

    required property var modelData
    screen: modelData

    readonly property color fg: Theme.foreground
    readonly property color muted: Theme.muted
    readonly property color accent: Theme.color4
    readonly property color surface: Qt.rgba(1, 1, 1, 0.045)

    readonly property var hyprMonitor: Hyprland.monitorFor(modelData)
    readonly property bool fullscreen: !!(hyprMonitor && hyprMonitor.activeWorkspace && hyprMonitor.activeWorkspace.hasFullscreen)
    readonly property int activeWs: hyprMonitor && hyprMonitor.activeWorkspace ? hyprMonitor.activeWorkspace.id : -1

    property bool open: false
    property bool pinned: false
    function toggle() { pinned = !open; open = !open }
    onOpenChanged: {
        if (open) { refresh(); closeTimer.interval = 1200; closeTimer.restart() }
    }

    // [{ id, name, label, special, windows: [{ address, cls, app, title, icon, floating, focused }] }]
    property var workspaces: []
    property int windowCount: 0

    function refresh() { if (!loader.running) loader.running = true }

    function cleanTitle(title, app, cls) {
        var t = (title || "").trim()
        // "Page title — Zen Browser" / "Note - Vault - Obsidian 1.15.1": drop the app suffix.
        var m = t.match(/^(.*\S)\s+[-—–|]\s+([^-—–|]+)$/)
        if (m) {
            var tail = m[2].toLowerCase()
            if ((app && tail.indexOf(app.toLowerCase().split(" ")[0]) >= 0) || (cls && tail.indexOf(cls.toLowerCase()) >= 0))
                t = m[1]
        }
        return t
    }

    function appName(cls) {
        if (!cls) return "Window"
        if (cls === "main-dropterm") return "Dropdown terminal"
        var e = DesktopEntries.heuristicLookup(cls)
        if (e && e.name) return e.name
        var s = cls.split(".").pop()
        return s.charAt(0).toUpperCase() + s.slice(1)
    }

    function iconFor(cls) {
        if (!cls) return Quickshell.iconPath("application-x-executable", true)
        var e = DesktopEntries.heuristicLookup(cls)
        return Quickshell.iconPath(e && e.icon ? e.icon : cls.toLowerCase(), "application-x-executable")
    }

    function parse(text) {
        var data
        try { data = JSON.parse(text) } catch (e) { return }
        var byName = {}
        var list = []
        var count = 0
        var clients = data.c || []
        clients.sort(function (a, b) { return (a.focusHistoryID || 0) - (b.focusHistoryID || 0) })
        for (var i = 0; i < clients.length; i++) {
            var c = clients[i]
            if (c.mapped === false || !c.workspace) continue
            if (!c.class && !c.title) continue
            var wname = c.workspace.name || String(c.workspace.id)
            var ws = byName[wname]
            if (!ws) {
                var special = wname.indexOf("special:") === 0
                ws = byName[wname] = {
                    id: special ? -1 : c.workspace.id,
                    name: wname,
                    label: special ? wname.slice(8).replace(/^S-/, "") : wname,
                    raw: special ? wname.slice(8) : wname,
                    special: special,
                    windows: []
                }
                list.push(ws)
            }
            var app = appName(c.class)
            ws.windows.push({
                address: c.address,
                cls: c.class || "",
                app: app,
                title: cleanTitle(c.title, app, c.class),
                icon: iconFor(c.class),
                floating: !!c.floating,
                focused: c.focusHistoryID === 0
            })
            count++
        }
        // The active workspace is listed even when it is empty.
        if (activeWs > 0 && !byName[String(activeWs)])
            list.push({ id: activeWs, name: String(activeWs), label: String(activeWs), raw: String(activeWs), special: false, windows: [] })
        list.sort(function (a, b) {
            if (a.special !== b.special) return a.special ? 1 : -1
            if (a.special) return a.label < b.label ? -1 : 1
            return a.id - b.id
        })
        workspaces = list
        windowCount = count
    }

    function goWorkspace(ws) {
        // pypr scratchpads live on special:S-<name>: let pypr show them (SUPER + A = term).
        if (ws.special && ws.raw.indexOf("S-") === 0) Quickshell.execDetached(["/usr/bin/pypr-client", "toggle", ws.raw.slice(2)])
        else if (ws.special) Hyprland.dispatch('hl.dsp.workspace.toggle_special("' + ws.raw + '")')
        else if (ws.id !== activeWs) Hyprland.dispatch('hl.dsp.focus({ workspace = "' + ws.id + '" })')
        close()
    }
    function goWindow(win) {
        Hyprland.dispatch('hl.dsp.focus({ window = "address:' + win.address + '" })')
        if (win.floating) Hyprland.dispatch('hl.dsp.window.bring_to_top()')
        close()
    }
    function close() { pinned = false; open = false }

    Process {
        id: loader
        command: ["bash", "-c", "printf '{\"c\":%s}' \"$(hyprctl clients -j)\""]
        stdout: StdioCollector { onStreamFinished: edge.parse(this.text) }
    }
    Timer { id: refreshTimer; interval: 120; onTriggered: edge.refresh() }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!edge.open) return
            var n = event.name
            if (n === "openwindow" || n === "closewindow" || n === "movewindow" || n === "movewindowv2"
                || n === "workspace" || n === "workspacev2" || n === "activewindow" || n === "windowtitlev2"
                || n === "destroyworkspace" || n === "changefloatingmode")
                refreshTimer.restart()
        }
    }

    anchors { top: true; bottom: true; left: true }
    implicitWidth: card.width + 40
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-glass"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region { item: edge.open ? zone : (edge.fullscreen ? null : trigger) }

    Timer { id: openTimer; interval: 160; onTriggered: edge.open = true }
    Timer { id: closeTimer; interval: 900; onTriggered: if (!zoneHover.hovered && !edge.pinned) edge.open = false }

    Item {
        id: trigger
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: 2
        height: parent.height * 0.62
        HoverHandler {
            onHoveredChanged: {
                if (hovered) { edge.refresh(); openTimer.restart() } else openTimer.stop()
            }
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: trigger.height * 0.5
        radius: 2
        color: edge.accent
        opacity: openTimer.running ? 0.8 : 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
    }

    // The card plus the gap to the screen edge. The card is a CHILD of the zone:
    // a HoverHandler on a sibling loses hover to the rows' handlers / Flickable.
    Item {
        id: zone
        x: 0
        anchors.verticalCenter: parent.verticalCenter
        width: card.x + card.width
        height: card.height
        HoverHandler {
            id: zoneHover
            onHoveredChanged: {
                if (hovered) closeTimer.stop()
                else { edge.pinned = false; closeTimer.interval = 350; closeTimer.restart() }
            }
        }

    Rectangle {
        id: card
        width: 330
        height: Math.min(content.implicitHeight + 36, edge.height * 0.86)
        y: 0
        x: edge.open ? 14 : -width - 8
        Behavior on x { NumberAnimation { duration: edge.open ? 420 : 260; easing.type: edge.open ? Easing.OutBack : Easing.InCubic; easing.overshoot: 0.9 } }
        opacity: edge.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: edge.open ? 220 : 240 } }
        visible: opacity > 0
        radius: 22
        color: Theme.cardTint(0.78)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.1)
        clip: true

        Flickable {
            anchors.fill: parent
            anchors.margins: 18
            contentHeight: content.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            ColumnLayout {
                id: content
                width: parent.width
                spacing: 12

                // Header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Rectangle {
                        Layout.preferredWidth: 42
                        Layout.preferredHeight: 42
                        radius: 13
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.rgba(edge.accent.r, edge.accent.g, edge.accent.b, 0.32) }
                            GradientStop { position: 1; color: Qt.rgba(edge.accent.r, edge.accent.g, edge.accent.b, 0.08) }
                        }
                        border.width: 1
                        border.color: Qt.rgba(edge.accent.r, edge.accent.g, edge.accent.b, 0.45)
                        GlassLabel { anchors.centerIn: parent; text: "\u{F0570}"; color: edge.accent; font.pixelSize: 22 }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        GlassLabel { text: "Workspaces"; color: edge.fg; font.pixelSize: 15; font.bold: true }
                        GlassLabel {
                            text: edge.workspaces.filter(function (w) { return !w.special && w.windows.length > 0 }).length
                                  + " in use  ·  " + edge.windowCount + (edge.windowCount === 1 ? " window" : " windows")
                            color: edge.muted; font.pixelSize: 11
                        }
                    }
                }

                Repeater {
                    model: edge.workspaces

                    Rectangle {
                        id: wsCard
                        required property var modelData
                        readonly property bool active: !modelData.special && modelData.id === edge.activeWs
                        Layout.fillWidth: true
                        Layout.preferredHeight: wsCol.implicitHeight + 20
                        radius: 16
                        color: active ? Qt.rgba(edge.accent.r, edge.accent.g, edge.accent.b, 0.10) : edge.surface
                        border.width: 1
                        border.color: active ? Qt.rgba(edge.accent.r, edge.accent.g, edge.accent.b, 0.45) : "transparent"

                        ColumnLayout {
                            id: wsCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 10
                            spacing: 4

                            // Workspace header: number badge, window count, SUPER + N hint
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 30
                                radius: 10
                                color: headHover.hovered ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 2
                                    anchors.rightMargin: 4
                                    spacing: 10
                                    Rectangle {
                                        Layout.preferredWidth: 28
                                        Layout.preferredHeight: 28
                                        radius: 9
                                        color: wsCard.active ? edge.accent : Qt.rgba(1, 1, 1, 0.08)
                                        GlassLabel {
                                            anchors.centerIn: parent
                                            text: wsCard.modelData.special ? "\u{F018D}" : wsCard.modelData.label
                                            color: wsCard.active ? Theme.onAccent : edge.fg
                                            font.pixelSize: 13; font.bold: true
                                        }
                                    }
                                    GlassLabel {
                                        Layout.fillWidth: true
                                        text: wsCard.modelData.special ? (wsCard.modelData.raw === "S-term" ? "scratchpad" : wsCard.modelData.label)
                                              : wsCard.modelData.windows.length === 0 ? "empty"
                                              : wsCard.modelData.windows.length + (wsCard.modelData.windows.length === 1 ? " window" : " windows")
                                        color: edge.muted; font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }
                                    Rectangle {
                                        visible: keyLabel.text.length > 0
                                        Layout.preferredHeight: 20
                                        Layout.preferredWidth: keyLabel.implicitWidth + 14
                                        radius: 6
                                        color: Qt.rgba(1, 1, 1, 0.06)
                                        border.width: 1
                                        border.color: Qt.rgba(1, 1, 1, 0.12)
                                        GlassLabel {
                                            id: keyLabel
                                            anchors.centerIn: parent
                                            text: wsCard.modelData.raw === "S-term" ? "SUPER A"
                                                  : !wsCard.modelData.special && wsCard.modelData.id >= 1 && wsCard.modelData.id <= 10 ? "SUPER " + (wsCard.modelData.id % 10) : ""
                                            color: wsCard.active ? edge.accent : edge.muted
                                            font.pixelSize: 9; font.bold: true
                                        }
                                    }
                                }
                                HoverHandler { id: headHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: edge.goWorkspace(wsCard.modelData) }
                            }

                            Repeater {
                                model: wsCard.modelData.windows

                                Rectangle {
                                    id: row
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 38
                                    radius: 10
                                    color: rowHover.hovered ? Qt.rgba(1, 1, 1, 0.07) : "transparent"
                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 4
                                        anchors.rightMargin: 6
                                        spacing: 10
                                        Image {
                                            Layout.preferredWidth: 24
                                            Layout.preferredHeight: 24
                                            source: row.modelData.icon
                                            sourceSize.width: 48
                                            sourceSize.height: 48
                                            smooth: true
                                            asynchronous: true
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 0
                                            GlassLabel {
                                                Layout.fillWidth: true
                                                text: row.modelData.app
                                                color: edge.fg; font.pixelSize: 12; font.bold: true
                                                elide: Text.ElideRight
                                            }
                                            GlassLabel {
                                                Layout.fillWidth: true
                                                visible: text.length > 0 && text !== row.modelData.app
                                                text: row.modelData.title
                                                color: edge.muted; font.pixelSize: 10
                                                elide: Text.ElideRight
                                            }
                                        }
                                        GlassLabel {
                                            visible: row.modelData.floating
                                            text: "\u{F05AF}"
                                            color: edge.muted; opacity: 0.6; font.pixelSize: 11
                                        }
                                        Rectangle {
                                            visible: row.modelData.focused
                                            Layout.preferredWidth: 6
                                            Layout.preferredHeight: 6
                                            radius: 3
                                            color: edge.accent
                                        }
                                    }
                                    HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: edge.goWindow(row.modelData) }
                                }
                            }
                        }
                    }
                }

                GlassLabel {
                    Layout.alignment: Qt.AlignHCenter
                    text: "click to jump  ·  SUPER + SHIFT + A  overview"
                    color: edge.muted
                    opacity: 0.7
                    font.pixelSize: 10
                }
            }
        }
    }
    }
}
