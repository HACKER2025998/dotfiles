import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "../theme"

// Recording chip of the "Lecture notes" app (~/.config/quickshell/lecture): floats
// centered just under the bar while a class is recorded. It lives in the island's
// window, under the island, so notifications and the calendar open over it and it
// shows again when they close; apps, even full screen, stay below (overlay layer).
//
// The app writes its state to $XDG_RUNTIME_DIR/lecture-notes.json about 10 times a
// second: { step: recording|saving|idle, startedAt, at, levels: [0..1, ...] }.
// Nothing runs here but a file watch until a recording starts.
Item {
    id: chip

    readonly property string stateFile: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/lecture-notes.json"
    property var st: ({})
    property double now: Date.now()
    // A crashed app stops writing: hide after 4 s of silence.
    readonly property bool active: (st.step === "recording" || st.step === "saving") && now - (st.at || 0) < 4000
    readonly property var levels: st.levels || []
    readonly property int elapsed: active ? Math.max(0, Math.round((now - st.startedAt) / 1000)) : 0

    function two(n) { return n < 10 ? "0" + n : "" + n }
    function clock(s) {
        const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60;
        return (h > 0 ? h + ":" + two(m) : m) + ":" + two(s % 60);
    }

    implicitWidth: body.width
    implicitHeight: body.height
    visible: active || body.opacity > 0

    FileView {
        path: chip.stateFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { chip.st = JSON.parse(text()) || {}; chip.now = Date.now() } catch (e) {} }
    }
    // The watch needs the file to exist.
    Process {
        running: true
        command: ["sh", "-c", '[ -e "$1" ] || printf "{}" > "$1"', "sh", chip.stateFile]
    }
    Timer {
        interval: 500
        repeat: true
        running: chip.st.step === "recording" || chip.st.step === "saving"
        onTriggered: chip.now = Date.now()
    }

    RectangularShadow {
        anchors.fill: body
        radius: body.radius
        blur: 16
        offset.y: 4
        color: Qt.rgba(0, 0, 0, 0.45)
        opacity: body.opacity
    }

    Rectangle {
        id: body
        width: row.implicitWidth + 24
        height: 36
        radius: 18
        color: Theme.bar
        border.width: 1
        border.color: Theme.border
        opacity: chip.active ? 1 : 0
        y: chip.active ? 0 : -14
        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.3 } }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 10

            // Mic with a breathing red dot
            Item {
                width: 18; height: 18
                anchors.verticalCenter: parent.verticalCenter
                Text { anchors.centerIn: parent; text: "\u{F036C}"; color: "#ff453a"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
                Rectangle {
                    width: 6; height: 6; radius: 3
                    anchors.right: parent.right; anchors.top: parent.top
                    color: "#ff453a"
                    SequentialAnimation on opacity {
                        running: chip.active && chip.st.step === "recording"
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.25; duration: 700; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
                    }
                }
            }

            // Live level bars, newest on the right
            Row {
                spacing: 2
                height: 22
                anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: 18
                    Rectangle {
                        required property int index
                        readonly property real v: chip.levels[index] || 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: Math.max(3, 22 * v)
                        radius: 1.5
                        color: Qt.rgba(1, 0.27, 0.23, 0.45 + 0.55 * v)
                        Behavior on height { NumberAnimation { duration: 90 } }
                    }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(implicitWidth, 50)
                horizontalAlignment: Text.AlignHCenter
                text: chip.st.step === "saving" ? "…" : chip.clock(chip.elapsed)
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.bold: true
                font.features: { "tnum": 1 }
            }

            // Stop: white circle with a red square, as on Apple's recorders
            Rectangle {
                width: 26; height: 26; radius: 13
                anchors.verticalCenter: parent.verticalCenter
                color: stopArea.containsMouse ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(1, 1, 1, 0.16)
                Behavior on color { ColorAnimation { duration: 120 } }
                Rectangle { anchors.centerIn: parent; width: 10; height: 10; radius: 2.5; color: "#ff453a" }
                MouseArea {
                    id: stopArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.execDetached(["qs", "-p", Quickshell.env("HOME") + "/.config/quickshell/lecture",
                                                        "ipc", "call", "lecture", "stop"])
                }
            }
        }
    }
}
