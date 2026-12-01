import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "i18n"

// Sound choice before a screen recording. Opened by hypr/scripts/ScreenRecord.sh
// (SUPER+ALT+S or the bar's record button) with: qs ipc call record open
// A choice runs ScreenRecord.sh --audio <id>, which then asks for the screen/area.
GlassPanel {
    id: panel

    readonly property string home: Quickshell.env("HOME")
    readonly property string stateFile: Quickshell.env("HOME") + "/.cache/screenrecord-audio"
    property string lastId: "system"
    readonly property var choices: [
        { id: "system", label: Lang.tr("Computer sound"), hint: "S", icon: "\u{F057E}" },
        { id: "mic", label: Lang.tr("Microphone"), hint: "M", icon: "\u{F036C}" },
        { id: "both", label: Lang.tr("Computer + mic"), hint: "D", icon: "\u{F057E} \u{F036C}" },
        { id: "none", label: Lang.tr("No sound"), hint: "A", icon: "\u{F075F}" }
    ]

    cardWidth: 36 + choices.length * 128 + (choices.length - 1) * 12
    cardHeight: 248
    focusItem: keys

    onOpened: {
        lastProc.running = true
        selected = Math.max(0, choices.findIndex(c => c.id === lastId))
    }

    function run(index) {
        var id = choices[index].id
        lastId = id
        close()
        launchTimer.command = ["sh", "-c", 'printf %s "$1" > "$2"; exec "$3" --audio "$1"', "sh",
                               id, stateFile, home + "/.config/hypr/scripts/ScreenRecord.sh"]
        launchTimer.restart()
    }

    // Lets the panel fade out first, so it is not in the area picker nor in the video.
    Timer {
        id: launchTimer
        property var command: []
        interval: 200
        onTriggered: Quickshell.execDetached(command)
    }

    Process {
        id: lastProc
        command: ["cat", panel.stateFile]
        stdout: StdioCollector {
            onStreamFinished: {
                var id = this.text.trim()
                var i = panel.choices.findIndex(c => c.id === id)
                if (i >= 0) { panel.lastId = id; panel.selected = i }
            }
        }
    }

    IpcHandler {
        target: "record"
        function open() { if (!panel.open) panel.show() }
        function toggle() { panel.toggle() }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 14

        RowLayout {
            Layout.fillWidth: true
            GlassLabel { text: Lang.tr("Record the screen"); color: panel.walForeground; font.pixelSize: 15; font.bold: true }
            Item { Layout.fillWidth: true }
            GlassLabel { text: Lang.tr("Which sound?  ·  Esc to cancel"); color: panel.walMuted; font.pixelSize: 11 }
        }

        Item {
            id: keys
            Layout.fillWidth: true
            Layout.fillHeight: true
            Keys.onPressed: event => {
                var n = panel.choices.length
                event.accepted = true
                if (event.key === Qt.Key_Escape) panel.close()
                else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) panel.selected = (panel.selected + 1) % n
                else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) panel.selected = (panel.selected + n - 1) % n
                else if (event.isAutoRepeat) return
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) panel.run(panel.selected)
                else if (event.modifiers === Qt.NoModifier) {
                    var i = panel.choices.findIndex(c => c.hint === event.text.toUpperCase())
                    if (i >= 0) panel.run(i)
                }
            }

            Row {
                anchors.fill: parent
                spacing: 12
                Repeater {
                    model: panel.choices
                    Rectangle {
                        id: tile
                        required property var modelData
                        required property int index
                        readonly property bool active: index === panel.selected
                        readonly property color tone: active ? panel.walAccent : panel.walForeground
                        width: (keys.width - 12 * (panel.choices.length - 1)) / panel.choices.length
                        height: keys.height
                        radius: 15
                        color: active ? panel.tint(tone, 0.2) : panel.surface
                        border.width: active ? 1 : 0
                        border.color: panel.tint(tone, 0.6)
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Column {
                            anchors.centerIn: parent
                            spacing: 10
                            GlassLabel { anchors.horizontalCenter: parent.horizontalCenter; text: tile.modelData.icon; color: tile.tone; font.pixelSize: 36 }
                            GlassLabel { anchors.horizontalCenter: parent.horizontalCenter; text: tile.modelData.label; color: panel.walForeground }
                            GlassLabel { anchors.horizontalCenter: parent.horizontalCenter; text: tile.modelData.hint; color: panel.walMuted; font.pixelSize: 11 }
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPositionChanged: mouse => panel.hover(this, mouse, tile.index)
                            onClicked: panel.run(tile.index)
                        }
                    }
                }
            }
        }
    }
}
