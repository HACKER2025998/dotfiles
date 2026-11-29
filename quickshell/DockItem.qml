import Quickshell
import QtQuick

// One tile of the dock: an app, the launcher, the trash or a separator.
Item {
    id: tile

    required property var modelData
    required property int index
    required property var dockWindow
    property real size: 50

    signal requestMenu(Item item)

    readonly property string kind: modelData.kind
    readonly property var windows: kind === "app" ? (DockState.windowsByKey[modelData.key] || []) : []
    readonly property bool running: windows.length > 0
    readonly property bool active: running && windows.some(w => w.address === DockState.activeAddress)
    readonly property string label: kind === "launcher" ? "Applications"
                                  : kind === "trash" ? "Trash"
                                  : modelData.name
    readonly property string iconSource: kind === "trash"
        ? Quickshell.iconPath(DockState.trashFull ? "user-trash-full" : "user-trash", "user-trash")
        : modelData.icon

    width: kind === "separator" ? dockWindow.sepWidth : size
    height: kind === "separator" ? dockWindow.base : size
    anchors.bottom: parent ? parent.bottom : undefined

    // Separator: a thin vertical line.
    Rectangle {
        visible: tile.kind === "separator"
        anchors.centerIn: parent
        width: 1
        height: parent.height - 8
        color: Qt.rgba(1, 1, 1, 0.22)
    }

    // ---- icon and its launch bounce ---------------------------------------
    property real bounce: 0
    SequentialAnimation {
        id: bounceAnim
        loops: 3
        alwaysRunToEnd: true
        NumberAnimation { target: tile; property: "bounce"; to: -tile.dockWindow.base * 0.42; duration: 290; easing.type: Easing.OutQuad }
        NumberAnimation { target: tile; property: "bounce"; to: 0; duration: 290; easing.type: Easing.InQuad }
    }
    onRunningChanged: if (running) bounceAnim.stop()

    Image {
        id: icon
        visible: tile.kind !== "separator"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: tile.size
        height: tile.size
        source: tile.iconSource
        sourceSize: Qt.size(128, 128)
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        asynchronous: true
        transform: Translate { y: tile.bounce }
        opacity: pointer.pressed ? 0.62 : 1
        Behavior on opacity { NumberAnimation { duration: 90 } }
    }

    // Running dot, in the shelf's bottom padding.
    Rectangle {
        visible: tile.running
        width: 4
        height: 4
        radius: 2
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height + (tile.dockWindow.pad - height) / 2
        color: Theme.foreground
        opacity: tile.active ? 0.95 : 0.55
        Behavior on opacity { NumberAnimation { duration: 150 } }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        enabled: tile.kind !== "separator"
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onContainsMouseChanged: tile.dockWindow.hoverItem(tile, containsMouse)
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) { tile.requestMenu(tile); return }
            if (tile.kind === "launcher") { DockState.openLauncher(); return }
            if (tile.kind === "trash") { DockState.openTrash(); return }
            if (mouse.button === Qt.MiddleButton) { DockState.launch(tile.modelData); bounceAnim.restart(); return }
            if (DockState.activate(tile.modelData)) bounceAnim.restart()
        }
    }
}
