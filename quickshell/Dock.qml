import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick

// macOS-style dock, one per screen. Pinned apps, then running ones, then the
// trash; icons swell under the pointer. It hides itself when a window reaches
// down to it (or something is fullscreen) and slides back up when the pointer
// touches the bottom edge, or when no window is in the way any more.
// Super+Shift+D turns it on and off (qs ipc call dock toggle). State: DockState.qml.
PanelWindow {
    id: dock

    required property var modelData
    screen: modelData

    // ---- geometry ----------------------------------------------------------
    readonly property int base: 50          // icon size at rest
    readonly property int maxIcon: 84       // icon size right under the pointer
    readonly property int spacing: 6
    readonly property int pad: 7            // icon to the top/bottom of the shelf
    readonly property int sidePad: 9
    readonly property int edgeGap: 6        // shelf to the bottom of the screen
    readonly property int sepWidth: 13
    readonly property int shelfHeight: base + pad * 2
    readonly property real reach: base * 3.1 // how far the swelling spreads

    readonly property var items: DockState.items

    function itemWidth(it) { return it.kind === "separator" ? sepWidth : base }
    readonly property var baseOffsets: {
        var o = [], x = 0
        for (var i = 0; i < items.length; i++) { o.push(x + itemWidth(items[i]) / 2); x += itemWidth(items[i]) + spacing }
        return o
    }
    readonly property real baseRowWidth: {
        var w = 0
        for (var i = 0; i < items.length; i++) w += itemWidth(items[i])
        return w + Math.max(0, items.length - 1) * spacing
    }
    readonly property real baseShelfWidth: baseRowWidth + sidePad * 2

    // ---- magnification -----------------------------------------------------
    property real pointerX: -1
    // The pointer is on the dock (not on the reveal strip while it is tucked away).
    readonly property bool inDock: fieldHover.hovered && slide < 0.5
    property real mag: dock.inDock && !menu.visible && pointerX >= 0 ? 1 : 0
    Behavior on mag { NumberAnimation { duration: 170; easing.type: Easing.OutQuad } }

    function sizeAt(i) {
        var it = items[i]
        if (!it || it.kind === "separator" || mag <= 0) return base
        var center = (width - baseRowWidth) / 2 + baseOffsets[i]
        var d = Math.abs(pointerX - center)
        if (d >= reach) return base
        var f = (Math.cos(Math.PI * d / reach) + 1) / 2
        return base + (maxIcon - base) * f * mag
    }

    // ---- hiding ------------------------------------------------------------
    readonly property var mon: DockState.monitors.find(m => m.name === (screen ? screen.name : "")) || null

    // 0: nothing in the way, 1: a window reaches the dock, 2: fullscreen.
    readonly property int cover: {
        var m = mon
        if (!m || !screen) return 0
        var shown = [m.activeWorkspace ? m.activeWorkspace.name : "", m.specialWorkspace ? m.specialWorkspace.name : ""]
        var x0 = m.x + (screen.width - baseShelfWidth) / 2, x1 = x0 + baseShelfWidth
        var y0 = m.y + screen.height - edgeGap - shelfHeight, y1 = m.y + screen.height
        var r = 0
        var cs = DockState.clients
        for (var i = 0; i < cs.length; i++) {
            var c = cs[i]
            if (!c.mapped || c.hidden || c.monitor !== m.id || !c.workspace) continue
            var ws = c.workspace.name || ""
            if (ws === "" || shown.indexOf(ws) < 0) continue
            if (c.fullscreen >= 2) return 2
            if (c.at[0] < x1 && c.at[0] + c.size[0] > x0 && c.at[1] < y1 && c.at[1] + c.size[1] > y0) r = 1
        }
        return r
    }

    property bool revealed: false
    readonly property bool shown: DockState.enabled && (cover === 0 || revealed || menu.visible)
    onCoverChanged: {
        if (cover === 2) revealed = false
        // A window just came over the dock (say, from a click on it): stay until the pointer leaves.
        else if (cover === 1 && inDock) revealed = true
    }

    // 0 = up, 1 = tucked under the screen edge.
    property real slide: shown ? 0 : 1
    Behavior on slide {
        NumberAnimation { duration: dock.shown ? 300 : 240; easing.type: dock.shown ? Easing.OutCubic : Easing.InCubic }
    }

    Timer { id: revealTimer; interval: 80; onTriggered: dock.revealed = true }
    Timer {
        id: hideTimer
        interval: 550
        onTriggered: if (!dock.inDock && !menu.visible) dock.revealed = false
    }
    Connections {
        target: dock
        function onInDockChanged() {
            if (dock.inDock) hideTimer.stop()
            else { dock.pointerX = -1; if (dock.revealed) hideTimer.restart() }
        }
    }
    onRevealedChanged: if (revealed && !dock.inDock) hideTimer.restart()
    Connections {
        target: menu
        function onVisibleChanged() { if (!menu.visible && dock.revealed && !dock.inDock) hideTimer.restart() }
    }

    // ---- window ------------------------------------------------------------
    visible: DockState.enabled || slide < 1
    anchors { bottom: true; left: true; right: true }
    implicitHeight: maxIcon + pad + edgeGap + 60
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell-dock"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Item { id: noInput; width: 0; height: 0 }
    mask: Region {
        item: dock.shown || dock.slide < 0.5 ? hitZone
            : (DockState.enabled && dock.cover !== 2 ? trigger : noInput)
    }

    // One hover handler on the parent of everything (handlers on siblings hide
    // the pointer from each other). Only input inside the mask arrives here.
    Item {
        id: field
        anchors.fill: parent

        HoverHandler {
            id: fieldHover
            onPointChanged: {
                dock.pointerX = point.position.x
                // Tucked away: the pointer on the bottom edge brings the dock up.
                if (!dock.shown && hovered && point.position.y >= field.height - 3) {
                    if (!revealTimer.running) revealTimer.restart()
                } else revealTimer.stop()
            }
            onHoveredChanged: if (!hovered) revealTimer.stop()
        }

        // A thin strip on the bottom edge that brings the dock back.
        Item {
            id: trigger
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: dock.baseShelfWidth + 160
            height: 2
        }

        // Takes the pointer: the shelf down to the screen edge, plus the room the
        // swollen icons need while hovered.
        Item {
            id: hitZone
            x: shelf.x
            width: shelf.width
            y: shelf.y - (dock.inDock ? dock.maxIcon - dock.base + 12 : 0)
            height: dock.height - y
        }

        Item {
            id: stage
            anchors.fill: parent
            transform: Translate { y: dock.slide * (dock.shelfHeight + dock.edgeGap + 14) }

            // The glass shelf.
            Rectangle {
                id: shelf
                width: row.width + dock.sidePad * 2
                height: dock.shelfHeight
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: dock.edgeGap
                radius: 20
                color: Theme.cardTint(0.42)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.16)

                // Faint top sheen, as on the macOS shelf.
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: parent.radius - 1
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.07) }
                        GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0) }
                    }
                }
            }

            Row {
                id: row
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: shelf.bottom
                anchors.bottomMargin: dock.pad
                height: dock.maxIcon
                spacing: dock.spacing

                Repeater {
                        model: ScriptModel { values: dock.items }
                    delegate: DockItem {
                        dockWindow: dock
                        size: dock.sizeAt(index)
                        onRequestMenu: it => menu.openFor(it)
                    }
                }
            }

            // Name above the icon under the pointer.
            Rectangle {
                id: tip
                property Item target: null
                visible: opacity > 0
                opacity: target && dock.mag > 0.5 && !menu.visible ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
                width: tipText.implicitWidth + 22
                height: 26
                radius: 8
                color: Theme.cardTint(0.82)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.12)
                x: target ? Math.round(row.x + target.x + target.width / 2 - width / 2) : x
                y: target ? Math.round(row.y + row.height - target.height - height - 12) : y
                Text {
                    id: tipText
                    anchors.centerIn: parent
                    text: tip.target ? tip.target.label : ""
                    color: Theme.foreground
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }
            }
        }
    }

    function hoverItem(it, on) {
        if (on) tip.target = it
        else if (tip.target === it) tip.target = null
    }

    DockMenu {
        id: menu
        dockWindow: dock
    }
}
