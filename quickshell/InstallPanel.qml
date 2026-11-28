import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

// Package installer. Toggle with: qs ipc call install toggle  (or: qs ipc call install open aur)
// Type to search, Tab switches source, Enter runs the install/remove in a kitty window.
GlassPanel {
    id: panel

    readonly property var modes: [
        { key: "repo",   name: "Packages",  icon: "\u{F03D7}", hint: "Search official repos (pacman)..." },
        { key: "aur",    name: "AUR",       icon: "\u{F08C7}", hint: "Search the AUR (paru)..." },
        { key: "remove", name: "Uninstall", icon: "\u{F0A7A}", hint: "Search installed packages..." }
    ]
    property int mode: 0
    property var results: []
    property bool searching: false
    readonly property string query: input.text.trim()

    cardWidth: 720
    cardHeight: 560
    focusItem: input
    onOpened: { input.text = ""; results = [] }

    function openMode(key) {
        for (var i = 0; i < modes.length; i++) if (modes[i].key === key) mode = i
        show()
    }
    function setMode(i) {
        mode = (i + modes.length) % modes.length
        selected = 0
        search()
    }

    function search() {
        searchProc.running = false
        if (query.length < 2) { results = []; searching = false; return }
        var m = modes[mode].key
        if (m === "repo") searchProc.command = ["pacman", "-Ss", "--color", "never", "--", query]
        else if (m === "aur") searchProc.command = ["paru", "-Ss", "--aur", "--color", "never", "--", query]
        else searchProc.command = ["pacman", "-Qs", "--color", "never", "--", query]
        searching = true
        searchProc.running = true
    }

    // pacman/paru -Ss output: "repo/name version [flags]" then an indented description line.
    function parse(text) {
        var lines = text.split("\n")
        var out = []
        var q = query.toLowerCase()
        for (var i = 0; i < lines.length; i++) {
            var l = lines[i]
            if (l.length === 0 || l[0] === " ") continue
            var m = l.match(/^(\S+)\/(\S+)\s+(\S+)(.*)$/)
            if (!m) continue
            var desc = (i + 1 < lines.length && lines[i + 1][0] === " ") ? lines[i + 1].trim() : ""
            var name = m[2]
            var rank = name === q ? 0 : name.startsWith(q) ? 1 : name.includes(q) ? 2 : 3
            out.push({ repo: m[1], name: name, version: m[3], installed: /installed/i.test(m[4]), desc: desc, rank: rank })
        }
        out.sort((a, b) => a.rank - b.rank || a.name.length - b.name.length || a.name.localeCompare(b.name))
        return out.slice(0, 80)
    }

    function run(pkg) {
        if (!pkg || !/^[A-Za-z0-9@._+-]+$/.test(pkg.name)) return
        var m = modes[mode].key
        var cmd = m === "repo"   ? "sudo pacman -S " + pkg.name
                : m === "aur"    ? "paru -S " + pkg.name
                :                  "sudo pacman -Rns " + pkg.name
        Quickshell.execDetached(["kitty", "--class", "kitty-install", "--title", "Install: " + pkg.name,
            "bash", "-c", "echo -e '\\e[1m> " + cmd + "\\e[0m\\n'; " + cmd + "; echo; read -n1 -s -p 'Done. Press any key to close...'"])
        close()
    }

    Timer { id: debounce; interval: 300; onTriggered: panel.search() }

    Process {
        id: searchProc
        stdout: StdioCollector {
            onStreamFinished: {
                panel.results = panel.parse(text)
                panel.selected = 0
                panel.searching = false
            }
        }
    }

    IpcHandler {
        target: "install"
        function toggle() { panel.toggle() }
        function open(key: string) { panel.openMode(key) }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        // Source chips
        Row {
            id: chips
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: panel.modes
                Rectangle {
                    id: chip
                    required property var modelData
                    required property int index
                    readonly property bool active: index === panel.mode
                    width: (chips.width - 8 * (panel.modes.length - 1)) / panel.modes.length
                    height: 36
                    radius: 10
                    color: active ? panel.walAccent : chipMouse.containsMouse ? panel.tint(panel.walForeground, 0.12) : panel.surface
                    Behavior on color { ColorAnimation { duration: 120 } }
                    GlassLabel {
                        anchors.centerIn: parent
                        text: chip.modelData.icon + "  " + chip.modelData.name
                        font.pixelSize: 13
                        font.bold: chip.active
                        color: chip.active ? "#0b0b0f" : panel.walForeground
                    }
                    MouseArea {
                        id: chipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { panel.setMode(chip.index); input.forceActiveFocus() }
                    }
                }
            }
        }

        // Search box
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 52
            radius: 14
            color: panel.surface
            border.width: 1
            border.color: panel.tint(panel.walAccent, 0.6)
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 12
                GlassLabel { text: "\u{F0349}"; color: panel.walMuted; font.pixelSize: 18 }
                TextInput {
                    id: input
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    verticalAlignment: TextInput.AlignVCenter
                    color: panel.walForeground
                    selectionColor: panel.tint(panel.walAccent, 0.5)
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 16
                    selectByMouse: true
                    clip: true
                    onTextChanged: debounce.restart()
                    GlassLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !input.text
                        text: panel.modes[panel.mode].hint
                        color: panel.walMuted
                        font.pixelSize: 16
                    }
                    Keys.onPressed: event => {
                        var n = panel.results.length
                        event.accepted = true
                        if (event.key === Qt.Key_Escape) panel.close()
                        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { if (n > 0) panel.run(panel.results[panel.selected]) }
                        else if (event.key === Qt.Key_Tab) panel.setMode(panel.mode + 1)
                        else if (event.key === Qt.Key_Backtab) panel.setMode(panel.mode - 1)
                        else if (event.key === Qt.Key_Down) { if (n > 0) panel.selected = Math.min(panel.selected + 1, n - 1); list.positionViewAtIndex(panel.selected, ListView.Contain) }
                        else if (event.key === Qt.Key_Up) { panel.selected = Math.max(panel.selected - 1, 0); list.positionViewAtIndex(panel.selected, ListView.Contain) }
                        else event.accepted = false
                    }
                }
                GlassLabel { visible: panel.searching; text: "\u{F0453}"; color: panel.walMuted; font.pixelSize: 14 }
            }
        }

        // Results
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            model: panel.results

            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                readonly property bool active: index === panel.selected
                width: list.width
                height: 54
                radius: 12
                color: active ? panel.tint(panel.walAccent, 0.2) : "transparent"
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        RowLayout {
                            spacing: 8
                            GlassLabel { text: row.modelData.name; font.pixelSize: 14; font.bold: true; color: row.active ? panel.walAccent : panel.walForeground }
                            GlassLabel { text: row.modelData.version; font.pixelSize: 11; color: panel.walMuted }
                            GlassLabel { text: row.modelData.repo; font.pixelSize: 11; color: panel.walMuted; opacity: 0.7 }
                            GlassLabel { visible: row.modelData.installed && panel.modes[panel.mode].key !== "remove"; text: "\u{F012C} installed"; font.pixelSize: 11; color: "#a6e3a1" }
                        }
                        GlassLabel { Layout.fillWidth: true; text: row.modelData.desc; font.pixelSize: 11; color: panel.walMuted; elide: Text.ElideRight }
                    }
                    GlassLabel { visible: row.active; text: panel.modes[panel.mode].key === "remove" ? "Remove \u{F0311}" : "Install \u{F0311}"; color: panel.walMuted; font.pixelSize: 12 }
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: mouse => panel.hover(this, mouse, row.index)
                    onClicked: panel.run(row.modelData)
                }
            }

            GlassLabel {
                anchors.centerIn: parent
                visible: panel.results.length === 0
                text: panel.searching ? "Searching..." : panel.query.length < 2 ? "Type at least 2 letters  ·  Tab: switch source  ·  Enter: run" : "No results"
                color: panel.walMuted
                font.pixelSize: 13
            }
        }
    }
}
