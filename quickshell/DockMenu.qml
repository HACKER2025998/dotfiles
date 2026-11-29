import Quickshell
import Quickshell.Hyprland
import QtQuick

// Right-click menu of a dock tile, opening above it: the app's windows, then
// New Window, Keep in Dock / Remove from Dock and Quit.
PopupWindow {
    id: menu

    required property var dockWindow
    property Item tile: null
    property var entries: []

    function openFor(t) {
        tile = t
        entries = build(t)
        var p = t.mapToItem(dockWindow.contentItem, t.width / 2, 0)
        anchor.rect.x = p.x
        anchor.rect.y = p.y - 12
        visible = true
    }
    function close() { visible = false }

    function build(t) {
        var it = t.modelData, out = []
        if (t.kind === "launcher") {
            out.push({ label: "Show Applications", run: () => DockState.openLauncher() })
            out.push({ sep: true })
            out.push({ label: "Hide Dock", hint: "Super+Shift+D", run: () => DockState.toggle() })
            return out
        }
        if (t.kind === "trash") {
            out.push({ label: "Open", run: () => DockState.openTrash() })
            out.push({ label: "Empty Trash", enabled: DockState.trashFull, run: () => DockState.emptyTrash() })
            return out
        }
        var wins = t.windows.slice(0, 8)
        for (var i = 0; i < wins.length; i++) {
            let w = wins[i]
            out.push({ label: w.title || it.name, check: w.address === DockState.activeAddress,
                       hint: "ws " + w.workspace, run: () => DockState.focusWindow(w) })
        }
        if (wins.length > 0) out.push({ sep: true })
        if (it.entry) out.push({ label: "New Window", run: () => DockState.launch(it) })
        if (it.entry) {
            if (DockState.isPinned(it.key)) out.push({ label: "Remove from Dock", run: () => DockState.unpin(it.key) })
            else out.push({ label: "Keep in Dock", run: () => DockState.pin(it.key) })
        }
        if (t.running) {
            out.push({ sep: true })
            out.push({ label: t.windows.length > 1 ? "Quit (" + t.windows.length + " windows)" : "Quit",
                       run: () => DockState.quit(it) })
        }
        return out
    }

    anchor.window: dockWindow
    anchor.rect.width: 1
    anchor.rect.height: 1
    anchor.edges: Edges.Top
    anchor.gravity: Edges.Top
    implicitWidth: 250
    implicitHeight: col.implicitHeight + 12
    color: "transparent"
    visible: false

    HyprlandFocusGrab {
        windows: [menu]
        active: menu.visible
        onCleared: menu.close()
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: 12
        color: Theme.cardTint(0.9)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.13)
        focus: true
        Keys.onEscapePressed: menu.close()

        opacity: menu.visible ? 1 : 0
        scale: menu.visible ? 1 : 0.96
        transformOrigin: Item.Bottom
        Behavior on opacity { NumberAnimation { duration: 120 } }
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

        Column {
            id: col
            x: 6
            y: 6
            width: menu.width - 12

            Text {
                text: menu.tile ? menu.tile.label : ""
                color: Theme.muted
                font.pixelSize: 11
                leftPadding: 10
                topPadding: 3
                height: 24
                verticalAlignment: Text.AlignVCenter
            }

            Repeater {
                model: menu.entries
                delegate: Item {
                    id: entry
                    required property var modelData
                    readonly property bool isSep: !!modelData.sep
                    readonly property bool isEnabled: modelData.enabled !== false
                    width: col.width
                    height: isSep ? 9 : 28

                    Rectangle {
                        visible: entry.isSep
                        anchors.centerIn: parent
                        width: parent.width - 16
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.1)
                    }
                    Rectangle {
                        visible: !entry.isSep
                        anchors.fill: parent
                        radius: 7
                        color: area.containsMouse && entry.isEnabled ? Theme.accent : "transparent"
                    }
                    Text {
                        visible: !entry.isSep && !!entry.modelData.check
                        x: 9
                        anchors.verticalCenter: parent.verticalCenter
                        text: "✓"
                        color: area.containsMouse ? Theme.onAccent : Theme.foreground
                        font.pixelSize: 11
                    }
                    Text {
                        id: label
                        visible: !entry.isSep
                        x: 24
                        width: parent.width - x - hint.width - 18
                        anchors.verticalCenter: parent.verticalCenter
                        text: entry.modelData.label || ""
                        elide: Text.ElideRight
                        color: !entry.isEnabled ? Theme.muted : area.containsMouse ? Theme.onAccent : Theme.foreground
                        font.pixelSize: 13
                    }
                    Text {
                        id: hint
                        visible: !entry.isSep && !!entry.modelData.hint
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: entry.modelData.hint || ""
                        color: area.containsMouse && entry.isEnabled ? Theme.onAccent : Theme.muted
                        font.pixelSize: 11
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        enabled: !entry.isSep && entry.isEnabled
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var run = entry.modelData.run
                            menu.close()
                            run()
                        }
                    }
                }
            }
        }
    }
}
