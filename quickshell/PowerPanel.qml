import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import "i18n"

// Power menu over a blurred screen, macOS style. Opened by the power icon at the right of
// the bar, the power button, or Ctrl+Alt+P: qs ipc call power toggle
GlassPanel {
    id: panel

    property bool canHibernate: false
    property string confirmId: ""
    property string uptime: ""
    readonly property string home: Quickshell.env("HOME")

    // Runs systemctl and says so if it is refused.
    function systemctl(verb) {
        return ["sh", "-c", 'systemctl "$1" || notify-send -u critical "$2" "$3"', "sh", verb, Lang.tr("Action failed"), Lang.trf("systemctl %1 failed (see journalctl -b)", verb)]
    }

    // confirm: needs a second press, since it ends running apps
    readonly property var actions: [
        { id: "suspend", label: Lang.tr("Sleep"), key: "V", icon: "\u{F0904}", confirm: false, main: true, cmd: systemctl("suspend-then-hibernate") },
        { id: "hibernate", label: Lang.tr("Hibernate"), key: "H", icon: "\u{F0717}", confirm: false, main: true, cmd: systemctl("hibernate") },
        { id: "reboot", label: Lang.tr("Restart"), key: "R", icon: "\u{F0709}", confirm: true, main: true, cmd: systemctl("reboot") },
        { id: "shutdown", label: Lang.tr("Shut Down"), key: "E", icon: "\u{F0425}", confirm: true, main: true, cmd: systemctl("poweroff") },
        { id: "lock", label: Lang.tr("Lock"), key: "L", icon: "\u{F033E}", confirm: false, main: false, cmd: [home + "/.config/hypr/scripts/LockScreen.sh"] },
        { id: "logout", label: Lang.tr("Log Out"), key: "D", icon: "\u{F0343}", confirm: true, main: false, cmd: ["hyprctl", "dispatch", "hl.dsp.exit()"] }
    ].filter(a => a.id !== "hibernate" || canHibernate)
    readonly property int mainCount: actions.filter(a => a.main).length

    WlrLayershell.namespace: "quickshell-power"       // blurs the whole screen (rules.lua)
    dimOpacity: 0.45
    cardColor: "transparent"
    cardBorder: "transparent"
    cardWidth: 36 + mainCount * 150
    cardHeight: 360
    focusItem: keys

    onOpened: {
        confirmId = ""
        infoProc.running = true
    }
    onSelectedChanged: if (confirmId !== "" && actions[selected].id !== confirmId) confirmId = ""

    function run(index) {
        var a = actions[index]
        selected = index
        if (a.confirm && confirmId !== a.id) {
            confirmId = a.id
            confirmTimer.restart()
            return
        }
        close()
        launchTimer.command = a.cmd
        launchTimer.restart()
    }

    // Lets the fade-out finish, so the menu is not on screen when locking or waking up.
    Timer {
        id: launchTimer
        property var command: []
        interval: 200
        onTriggered: Quickshell.execDetached(command)
    }
    Timer { id: confirmTimer; interval: 4000; onTriggered: panel.confirmId = "" }

    Process {
        id: infoProc
        command: ["sh", "-c", "uptime -p; busctl call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager CanHibernate"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = this.text.split("\n")
                panel.uptime = lines[0]
                panel.canHibernate = lines.length > 1 && lines[1].includes('"yes"')
            }
        }
    }

    IpcHandler {
        target: "power"
        function toggle() { panel.toggle() }
    }

    Item {
        id: keys
        anchors.fill: parent
        Keys.onPressed: event => {
            var n = panel.actions.length
            event.accepted = true
            if (event.key === Qt.Key_Escape) panel.close()
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) panel.selected = (panel.selected + 1) % n
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) panel.selected = (panel.selected + n - 1) % n
            else if (event.key === Qt.Key_Down && panel.selected < panel.mainCount) panel.selected = panel.mainCount
            else if (event.key === Qt.Key_Up && panel.selected >= panel.mainCount) panel.selected = 0
            else if (event.isAutoRepeat) return  // a held key must not confirm itself
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) panel.run(panel.selected)
            else if (event.modifiers === Qt.NoModifier) {
                var i = panel.actions.findIndex(a => a.key === event.text.toUpperCase())
                if (i >= 0) panel.run(i)
            }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Big round buttons
            Row {
                Layout.alignment: Qt.AlignHCenter
                Repeater {
                    model: panel.actions
                    Item {
                        id: big
                        required property var modelData
                        required property int index
                        readonly property bool active: index === panel.selected
                        readonly property bool asking: panel.confirmId === modelData.id
                        visible: modelData.main
                        width: visible ? 150 : 0
                        height: 170

                        Rectangle {
                            id: circle
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 6
                            width: 96
                            height: 96
                            radius: 48
                            color: big.asking ? panel.walRed : big.active ? Qt.rgba(1, 1, 1, 0.92) : Qt.rgba(1, 1, 1, 0.14)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.18)
                            scale: big.active ? 1.07 : 1
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                            GlassLabel {
                                anchors.centerIn: parent
                                text: big.modelData.icon
                                color: big.active || big.asking ? "#111114" : "#ffffff"
                                font.pixelSize: 40
                            }
                        }
                        GlassLabel {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 120
                            text: big.modelData.label
                            color: "#ffffff"
                            font.pixelSize: 14
                            font.bold: big.active
                        }
                        GlassLabel {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 142
                            text: big.asking ? Lang.tr("Press again") : big.modelData.key
                            color: big.asking ? panel.walRed : Qt.rgba(1, 1, 1, 0.5)
                            font.pixelSize: 11
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPositionChanged: mouse => panel.hover(this, mouse, big.index)
                            onClicked: panel.run(big.index)
                        }
                    }
                }
            }

            Item { Layout.preferredHeight: 26 }

            // Lock and log out, smaller
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 12
                Repeater {
                    model: panel.actions
                    Rectangle {
                        id: pill
                        required property var modelData
                        required property int index
                        readonly property bool active: index === panel.selected
                        readonly property bool asking: panel.confirmId === modelData.id
                        visible: !modelData.main
                        width: visible ? 190 : 0
                        height: 38
                        radius: 19
                        color: asking ? panel.walRed : active ? Qt.rgba(1, 1, 1, 0.92) : Qt.rgba(1, 1, 1, 0.1)
                        Behavior on color { ColorAnimation { duration: 120 } }
                        GlassLabel {
                            anchors.centerIn: parent
                            text: pill.modelData.icon + "  " + (pill.asking ? Lang.tr("Press again") : pill.modelData.label)
                            color: pill.active || pill.asking ? "#111114" : "#ffffff"
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPositionChanged: mouse => panel.hover(this, mouse, pill.index)
                            onClicked: panel.run(pill.index)
                        }
                    }
                }
            }

            Item { Layout.fillHeight: true }

            GlassLabel {
                Layout.alignment: Qt.AlignHCenter
                text: Lang.tr("Esc to cancel") + (panel.uptime ? "  ·  " + (Lang.french ? panel.uptime.replace(/^up/, "allumé depuis") : panel.uptime) : "")
                color: Qt.rgba(1, 1, 1, 0.5)
                font.pixelSize: 11
            }
        }
    }
}
