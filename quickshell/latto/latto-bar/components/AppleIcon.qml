import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../../latto-island/theme"

// An icon drawn by scripts/applebar.py, the same script the old Waybar used:
// the iOS-style battery, or the Claude / Codex / Gemini agent logos (dimmed when no
// session is running). The script prints the SVG path, then the tooltip.
Item {
    id: root
    property string kind: "battery"          // battery | claude | codex | gemini
    property int interval: 10000
    property real iconHeight: 17
    property var command: []                 // run on left click, if set
    property string path: ""
    property string tooltip: ""

    readonly property string script: Quickshell.env("HOME") + "/.config/quickshell/latto/latto-bar/scripts/applebar.py"

    implicitWidth: (image.status === Image.Ready ? image.paintedWidth : iconHeight) + 12
    implicitHeight: 28
    visible: path !== ""

    function refresh() { if (!reader.running) reader.running = true }

    Process {
        id: reader
        command: ["python3", root.script, root.kind]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n");
                root.path = (lines[0] || "").trim();
                root.tooltip = lines.slice(1).join("\n").trim();
            }
        }
    }
    Timer {
        interval: root.interval
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Rectangle {
        anchors.fill: parent
        radius: 9
        color: pointer.containsMouse && root.command.length > 0 ? Theme.surfaceRaised : "transparent"
        Behavior on color { ColorAnimation { duration: 140 } }
    }

    Image {
        id: image
        anchors.centerIn: parent
        source: root.path ? "file://" + root.path : ""
        height: root.iconHeight
        fillMode: Image.PreserveAspectFit
        // Render the SVG at the size it is shown, so it stays sharp.
        sourceSize.height: root.iconHeight * 2
        smooth: true
        asynchronous: true
        cache: false
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.command.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onEntered: root.refresh()
        onClicked: if (root.command.length > 0) Quickshell.execDetached(root.command)
    }

    ToolTip {
        parent: root
        visible: pointer.containsMouse && root.tooltip !== ""
        text: root.tooltip
        delay: 500
        timeout: 6000
        padding: 9
        topPadding: 6
        bottomPadding: 6
        y: root.height + 7
        contentItem: Text {
            text: root.tooltip
            color: Theme.textSecondary
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.weight: Font.Medium
        }
        background: Rectangle {
            radius: 8
            color: Theme.button
            border.width: 1
            border.color: Theme.border
        }
    }
}
