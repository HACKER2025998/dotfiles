import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import "i18n"

// Overview of every workspace and its windows (SUPER+SHIFT+A, qs ipc call overview toggle).
// Click a window: go to it. Click a workspace: go there. Drag a window onto another
// workspace (or onto "+") to move it there. Type to find an app, Enter goes to it.
// Arrows pick a workspace, 1-9 jump to one, Esc closes.
PanelWindow {
    id: ov

    property bool open: false
    property var monitor: ({ name: "", x: 0, y: 0, w: 1920, h: 1080 })
    property var tiles: []            // [{ id, name, isNew, windows: [{ address, cls, title, x, y, w, h, floating }] }]
    property int activeWs: 1
    property string wallpaper: ""
    property string query: ""
    property int selected: 0
    property int matchCount: 0

    // drag state
    property var dragWin: null
    property int dropIndex: -1
    property point dragPos: Qt.point(0, 0)

    readonly property color accent: Theme.accent
    readonly property color fg: Theme.foreground
    readonly property real aspect: monitor.w / Math.max(1, monitor.h)

    function toggle() { open ? close() : show() }
    function close() { open = false; dragWin = null; dropIndex = -1 }
    function show() {
        var focused = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        var target = Quickshell.screens.find(s => s.name === focused)
        if (target) screen = target
        query = ""
        search.text = ""
        Hyprland.refreshToplevels()
        refresh()
        open = true
        focusTimer.restart()
    }

    function refresh() { if (!loader.running) loader.running = true; else refreshTimer.restart() }

    function matches(win) {
        if (!query) return true
        var q = query.toLowerCase()
        return win.cls.toLowerCase().indexOf(q) >= 0 || win.title.toLowerCase().indexOf(q) >= 0
    }

    function countMatches() {
        var n = 0
        for (var i = 0; i < tiles.length; i++)
            for (var j = 0; j < tiles[i].windows.length; j++)
                if (matches(tiles[i].windows[j])) n++
        matchCount = n
    }
    onQueryChanged: countMatches()

    function firstMatch() {
        // Most recently used matching window first.
        var best = null
        for (var i = 0; i < tiles.length; i++)
            for (var j = 0; j < tiles[i].windows.length; j++) {
                var w = tiles[i].windows[j]
                if (matches(w) && (!best || w.focusId < best.focusId)) best = w
            }
        return best
    }

    function toplevelFor(address) {
        var list = Hyprland.toplevels.values
        for (var i = 0; i < list.length; i++) {
            var a = list[i].address
            if (a === address || "0x" + a === address) return list[i].wayland
        }
        return null
    }

    function dispatch(lua) { Hyprland.dispatch(lua) }

    function goWorkspace(id) {
        // workspace_back_and_forth is on: never re-dispatch the current one.
        if (id !== activeWs) dispatch('hl.dsp.focus({ workspace = "' + id + '" })')
        close()
    }

    function goWindow(win) {
        // Focusing a window also switches to its workspace.
        dispatch('hl.dsp.focus({ window = "address:' + win.address + '" })')
        if (win.floating) dispatch('hl.dsp.window.bring_to_top()')
        close()
    }

    function moveWindow(win, wsId) {
        if (wsId === win.wsId) return
        dispatch('hl.dsp.window.move({ window = "address:' + win.address + '", workspace = "' + wsId + '", follow = false })')
        refreshTimer.restart()
    }

    function tileIndexAt(px, py) {
        for (var i = 0; i < tileRepeater.count; i++) {
            var t = tileRepeater.itemAt(i)
            if (!t) continue
            var p = t.mapFromItem(null, px, py)
            if (p.x >= 0 && p.y >= 0 && p.x <= t.width && p.y <= t.height) return i
        }
        return -1
    }

    function parse(text) {
        var d
        try { d = JSON.parse(text) } catch (e) { console.warn("overview: bad json", e); return }
        var focusedName = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        var m = d.m.find(x => x.name === focusedName) || d.m.find(x => x.focused) || d.m[0]
        if (!m) return
        var rot = m.transform % 2 === 1
        var mw = (rot ? m.height : m.width) / m.scale, mh = (rot ? m.width : m.height) / m.scale
        monitor = { name: m.name, x: m.x, y: m.y, w: mw, h: mh }
        activeWs = m.activeWorkspace ? m.activeWorkspace.id : 1

        var wp = (d.wp || "").split("\n").find(l => l.indexOf(m.name + ":") >= 0) || d.wp || ""
        var mm = wp.match(/image: (.*)$/)
        wallpaper = mm ? mm[1].trim() : ""

        var ws = d.w.filter(w => w.id > 0 && (w.monitor === m.name || w.id === activeWs))
        if (!ws.find(w => w.id === activeWs)) ws.push({ id: activeWs, name: String(activeWs) })
        ws.sort((a, b) => a.id - b.id)

        var list = []
        var maxId = 0
        for (var i = 0; i < ws.length; i++) {
            var id = ws[i].id
            maxId = Math.max(maxId, id)
            var wins = d.c.filter(c => c.mapped && !c.hidden && c.workspace && c.workspace.id === id)
                .sort((a, b) => b.focusHistoryID - a.focusHistoryID)   // most recent drawn last (on top)
                .map(c => ({
                    address: c.address, cls: c.class || c.initialClass || "", title: c.title || "",
                    x: c.at[0] - m.x, y: c.at[1] - m.y, w: c.size[0], h: c.size[1],
                    floating: c.floating, wsId: id, focusId: c.focusHistoryID
                }))
            list.push({ id: id, name: ws[i].name || String(id), isNew: false, windows: wins })
        }
        list.push({ id: maxId + 1, name: String(maxId + 1), isNew: true, windows: [] })
        tiles = list
        if (!open || selected >= tiles.length) selected = Math.max(0, tiles.findIndex(t => t.id === activeWs))
        countMatches()
    }

    Process {
        id: loader
        command: ["bash", "-c",
            "jq -n --argjson c \"$(hyprctl clients -j)\" --argjson w \"$(hyprctl workspaces -j)\" " +
            "--argjson m \"$(hyprctl monitors -j)\" --arg wp \"$(awww query 2>/dev/null)\" '{c:$c,w:$w,m:$m,wp:$wp}'"]
        stdout: StdioCollector { onStreamFinished: ov.parse(text) }
    }
    Timer { id: refreshTimer; interval: 120; onTriggered: ov.refresh() }
    Timer { id: focusTimer; interval: 0; onTriggered: if (ov.open) search.forceActiveFocus() }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!ov.open) return
            var n = event.name
            if (n === "openwindow" || n === "closewindow" || n === "movewindow" || n === "movewindowv2"
                || n === "workspace" || n === "workspacev2" || n === "createworkspace" || n === "destroyworkspace"
                || n === "changefloatingmode")
                refreshTimer.restart()
        }
    }

    IpcHandler {
        target: "overview"
        function toggle(): void { ov.toggle() }
        function open(): void { if (!ov.open) ov.show() }
        function close(): void { if (ov.open) ov.close() }
    }

    visible: open
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-glass"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.55
    }
    MouseArea { anchors.fill: parent; onClicked: ov.close() }

    Item {
        id: stage
        anchors.fill: parent
        opacity: ov.open ? 1 : 0
        scale: ov.open ? 1 : 0.97
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        // Search pill
        Rectangle {
            id: pill
            anchors.horizontalCenter: parent.horizontalCenter
            y: 34
            width: 420; height: 42; radius: 21
            color: Theme.cardTint(0.75)
            border.width: 1
            border.color: search.text ? Qt.rgba(ov.accent.r, ov.accent.g, ov.accent.b, 0.8) : Qt.rgba(1, 1, 1, 0.12)
            MouseArea { anchors.fill: parent; onClicked: search.forceActiveFocus() }

            Text {
                id: glass
                anchors.left: parent.left; anchors.leftMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F0349}"
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 17
                color: Qt.rgba(ov.fg.r, ov.fg.g, ov.fg.b, 0.6)
            }
            TextInput {
                id: search
                anchors.left: glass.right; anchors.leftMargin: 10
                anchors.right: count.left; anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                color: ov.fg
                font.pixelSize: 15
                clip: true
                selectByMouse: true
                onTextChanged: ov.query = text.trim()
                Text {
                    anchors.fill: parent
                    visible: !search.text
                    text: Lang.tr("Search open apps…")
                    color: Qt.rgba(ov.fg.r, ov.fg.g, ov.fg.b, 0.4)
                    font.pixelSize: 15
                }
                Keys.onPressed: event => {
                    var cols = grid.cols
                    if (event.key === Qt.Key_Escape) {
                        if (search.text) search.text = ""; else ov.close()
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        var w = ov.query ? ov.firstMatch() : null
                        if (w) ov.goWindow(w)
                        else if (!ov.query && ov.tiles[ov.selected]) ov.goWorkspace(ov.tiles[ov.selected].id)
                    } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) {
                        ov.selected = (ov.selected + 1) % ov.tiles.length
                    } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) {
                        ov.selected = (ov.selected - 1 + ov.tiles.length) % ov.tiles.length
                    } else if (event.key === Qt.Key_Down) {
                        ov.selected = Math.min(ov.tiles.length - 1, ov.selected + cols)
                    } else if (event.key === Qt.Key_Up) {
                        ov.selected = Math.max(0, ov.selected - cols)
                    } else if (!search.text && event.text >= "1" && event.text <= "9") {
                        ov.goWorkspace(Number(event.text))
                    } else return
                    event.accepted = true
                }
            }
            Text {
                id: count
                anchors.right: parent.right; anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                visible: !!ov.query
                text: ov.matchCount === 0 ? Lang.tr("none") : ov.matchCount === 1 ? Lang.tr("1 window") : Lang.trf("%1 windows", ov.matchCount)
                color: ov.matchCount === 0 ? Theme.red : Qt.rgba(ov.fg.r, ov.fg.g, ov.fg.b, 0.6)
                font.pixelSize: 12
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 18
            text: Lang.tr("Click: go   ·   Drag a window onto a desktop: move it   ·   Enter: open   ·   1-9: desktop   ·   Esc: close")
            color: Qt.rgba(ov.fg.r, ov.fg.g, ov.fg.b, 0.45)
            font.pixelSize: 12
        }

        // Workspace grid
        Item {
            id: grid
            anchors.top: pill.bottom; anchors.topMargin: 30
            anchors.bottom: parent.bottom; anchors.bottomMargin: 50
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: 48; anchors.rightMargin: 48

            readonly property int n: ov.tiles.length
            readonly property real gap: 28
            readonly property real labelH: 30
            // Pick the column count that gives the biggest tiles.
            readonly property var fit: {
                var best = { cols: 1, w: 0 }
                for (var c = 1; c <= Math.max(1, n); c++) {
                    var r = Math.ceil(n / c)
                    var w = Math.min((width - (c - 1) * gap) / c, ((height - (r - 1) * gap) / r - labelH) * ov.aspect)
                    if (w > best.w) best = { cols: c, w: w }
                }
                best.w = Math.min(best.w, width * 0.46)
                return best
            }
            readonly property int cols: fit.cols
            readonly property real tileW: Math.max(80, fit.w)
            readonly property real tileH: tileW / ov.aspect
            readonly property int rows: Math.ceil(n / cols)
            readonly property real blockW: cols * tileW + (cols - 1) * gap
            readonly property real blockH: rows * (tileH + labelH) + (rows - 1) * gap

            Repeater {
                id: tileRepeater
                model: ov.tiles

                delegate: Item {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property bool isActive: modelData.id === ov.activeWs
                    readonly property bool isDrop: ov.dragWin !== null && ov.dropIndex === index && ov.dragWin.wsId !== modelData.id
                    readonly property bool anyMatch: !ov.query || modelData.windows.some(w => ov.matches(w))
                    readonly property real s: width / ov.monitor.w

                    readonly property int col: index % grid.cols
                    readonly property int row: Math.floor(index / grid.cols)
                    readonly property int rowCount: row === grid.rows - 1 ? grid.n - row * grid.cols : grid.cols
                    readonly property real rowOffset: (grid.cols - rowCount) * (grid.tileW + grid.gap) / 2

                    x: (grid.width - grid.blockW) / 2 + rowOffset + col * (grid.tileW + grid.gap)
                    y: (grid.height - grid.blockH) / 2 + row * (grid.tileH + grid.labelH + grid.gap)
                    width: grid.tileW
                    height: grid.tileH
                    opacity: anyMatch ? 1 : 0.35
                    Behavior on opacity { NumberAnimation { duration: 120 } }

                    Rectangle {
                        id: frame
                        anchors.fill: parent
                        radius: 14
                        clip: true
                        color: Theme.cardTint(0.6)
                        layer.enabled: true

                        Image {
                            anchors.fill: parent
                            source: ov.wallpaper ? "file://" + ov.wallpaper : ""
                            fillMode: Image.PreserveAspectCrop
                            sourceSize.width: 640
                            asynchronous: true
                            cache: true
                            opacity: tile.modelData.isNew ? 0.35 : 0.9
                        }
                        Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.18 }

                        Text {
                            anchors.centerIn: parent
                            visible: tile.modelData.isNew
                            text: "+"
                            color: Qt.rgba(1, 1, 1, 0.7)
                            font.pixelSize: Math.max(24, tile.height * 0.25)
                            font.weight: Font.Light
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: if (!ov.dragWin) ov.selected = tile.index
                            onClicked: ov.goWorkspace(tile.modelData.id)
                        }

                        Repeater {
                            model: tile.modelData.windows
                            delegate: Item {
                                id: win
                                required property var modelData
                                readonly property bool hit: ov.matches(modelData)
                                readonly property bool beingDragged: ov.dragWin && ov.dragWin.address === modelData.address
                                x: modelData.x * tile.s
                                y: modelData.y * tile.s
                                width: Math.max(12, modelData.w * tile.s)
                                height: Math.max(12, modelData.h * tile.s)
                                opacity: beingDragged ? 0.25 : (hit ? 1 : 0.2)

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 6
                                    color: Theme.cardTint(0.85)
                                    clip: true
                                    ScreencopyView {
                                        id: shot
                                        anchors.fill: parent
                                        captureSource: ov.open ? ov.toplevelFor(win.modelData.address) : null
                                        live: ov.open
                                    }
                                    Image {
                                        anchors.centerIn: parent
                                        visible: !shot.hasContent
                                        width: Math.min(48, parent.width * 0.4); height: width
                                        source: ov.iconFor(win.modelData.cls)
                                        sourceSize: Qt.size(64, 64)
                                    }
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 6
                                    color: "transparent"
                                    border.width: winMouse.containsMouse || (ov.query && win.hit) ? 2 : 1
                                    border.color: winMouse.containsMouse || (ov.query && win.hit)
                                        ? ov.accent : Qt.rgba(1, 1, 1, 0.15)
                                }
                                // App icon badge
                                Image {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom; anchors.bottomMargin: -Math.min(10, height / 2)
                                    visible: shot.hasContent && tile.width > 220
                                    width: Math.max(18, Math.min(34, tile.width * 0.075)); height: width
                                    source: ov.iconFor(win.modelData.cls)
                                    sourceSize: Qt.size(64, 64)
                                }

                                MouseArea {
                                    id: winMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    property point start
                                    property bool moved: false
                                    onEntered: if (!ov.dragWin) ov.selected = tile.index
                                    onPressed: mouse => { start = Qt.point(mouse.x, mouse.y); moved = false }
                                    onPositionChanged: mouse => {
                                        if (!pressed) return
                                        if (!moved && Math.abs(mouse.x - start.x) + Math.abs(mouse.y - start.y) > 6) {
                                            moved = true
                                            ov.dragWin = win.modelData
                                            proxy.w = win.width; proxy.h = win.height
                                            proxy.grabX = start.x; proxy.grabY = start.y
                                            proxy.source = ov.toplevelFor(win.modelData.address)
                                        }
                                        if (moved) {
                                            var p = mapToItem(null, mouse.x, mouse.y)
                                            ov.dragPos = p
                                            ov.dropIndex = ov.tileIndexAt(p.x, p.y)
                                        }
                                    }
                                    onReleased: mouse => {
                                        if (moved) {
                                            var target = ov.dropIndex >= 0 ? ov.tiles[ov.dropIndex] : null
                                            if (target) ov.moveWindow(win.modelData, target.id)
                                            ov.dragWin = null
                                            ov.dropIndex = -1
                                            proxy.source = null
                                        }
                                    }
                                    onClicked: if (!moved) ov.goWindow(win.modelData)
                                }
                            }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -3
                        radius: 17
                        color: "transparent"
                        border.width: tile.isDrop ? 3 : (tile.isActive || ov.selected === tile.index ? 2 : 0)
                        border.color: tile.isDrop ? ov.accent
                            : ov.selected === tile.index ? Qt.rgba(1, 1, 1, 0.85)
                            : Qt.rgba(ov.accent.r, ov.accent.g, ov.accent.b, 0.7)
                    }

                    Text {
                        anchors.top: parent.bottom; anchors.topMargin: 8
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: tile.modelData.isNew ? Lang.tr("New desktop")
                            : Lang.trf("Desktop %1", tile.modelData.name) + (tile.modelData.windows.length
                                ? "  ·  " + tile.modelData.windows.length : "")
                        color: tile.isActive ? ov.accent : Qt.rgba(ov.fg.r, ov.fg.g, ov.fg.b, 0.8)
                        font.pixelSize: 13
                        font.weight: tile.isActive ? Font.DemiBold : Font.Normal
                    }
                }
            }
        }

        // What follows the pointer while a window is dragged.
        Rectangle {
            id: proxy
            property real w: 100
            property real h: 60
            property real grabX: 0
            property real grabY: 0
            property var source: null
            visible: ov.dragWin !== null
            x: ov.dragPos.x - grabX
            y: ov.dragPos.y - grabY
            width: w; height: h
            radius: 6
            color: Theme.cardTint(0.9)
            border.width: 2
            border.color: ov.accent
            clip: true
            ScreencopyView {
                anchors.fill: parent
                anchors.margins: 2
                captureSource: proxy.visible ? proxy.source : null
                live: proxy.visible
            }
        }
    }

    function iconFor(cls) {
        if (!cls) return Quickshell.iconPath("application-x-executable", true)
        var e = DesktopEntries.heuristicLookup(cls)
        return Quickshell.iconPath(e && e.icon ? e.icon : cls.toLowerCase(), "application-x-executable")
    }
}
