//@ pragma AppId lecture-notes

import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts
import "i18n"

// Lecture notes: records a class, then an AI agent turns it into a Markdown file.
// Opened by ../scripts/lecture.sh (SUPER+SHIFT+R or the "Lecture notes" launcher entry).
// Its own Quickshell instance: nothing runs until it is called, and it quits once the
// recording is handed to process.sh.
//
//   1. centered panel: pick the agent (Claude, Gemini, Codex); a signed-out agent opens
//      its sign-in in a terminal + browser, and the panel comes back once signed in
//   2. name the notes file
//   3. recording: the panel goes; latto's island shows a chip under the bar (mic, live
//      level bars, time, stop button) on every workspace, over full-screen apps too.
//      The state goes through $XDG_RUNTIME_DIR/lecture-notes.json (see publish()).
//   4. stop: process.sh (detached) transcribes with whisper.cpp, the agent writes the
//      notes, only <name>.md stays in ~/Documents/Notes; notifications on the way.
ShellRoot {
    id: app

    readonly property string home: Quickshell.env("HOME")
    readonly property string here: home + "/.config/quickshell/lecture"
    readonly property string iconDir: home + "/.config/quickshell/latto/latto-bar/icons"
    readonly property string outDir: Quickshell.env("LECTURE_NOTES_DIR") || home + "/Documents/Notes"
    readonly property string cacheDir: home + "/.cache/lecture-notes"
    readonly property string agentFile: home + "/.cache/lecture-notes.agent"

    readonly property var agents: [
        { id: "claude", name: "Claude", by: "Claude Code", color: "#d97757", key: "C" },
        { id: "gemini", name: "Gemini", by: "Gemini CLI", color: "#4f8ff7", key: "G" },
        { id: "codex", name: "Codex", by: "Codex CLI", color: "#7a9dff", key: "X" }
    ]
    property var status: ({})          // agent id -> ok | signedout | missing
    property bool checked: false
    property int selected: 0
    property int agentIndex: 0
    readonly property var agent: agents[agentIndex]

    // agent | login | name | starting | recording | saving | quitting
    property string step: "agent"
    property string message: ""
    readonly property bool setupOpen: step === "agent" || step === "name"
    readonly property bool pillOpen: step === "recording" || step === "saving"

    property string jobDir: ""
    property double startedAt: 0
    property int elapsed: 0
    property string recError: ""

    // Level meter: last RMS levels (0..1), oldest first.
    readonly property int barCount: 18
    property var levels: Array(barCount).fill(0)
    // Auto gain: this laptop's mic clips at its usual volume. While recording, a clipping
    // input is turned down step by step; the old volume comes back at the end.
    property int origVolume: -1
    property int volume: -1
    property var clipped: []
    property double lastGainChange: 0

    function shortPath(p) { return p.startsWith(home) ? "~" + p.slice(home.length) : p }
    function two(n) { return n < 10 ? "0" + n : "" + n }
    function clock(s) {
        var h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60
        return (h > 0 ? h + ":" + two(m) : m) + ":" + two(s % 60)
    }
    function defaultName() {
        var d = new Date()
        return Lang.tr("Class") + " " + d.getFullYear() + "-" + two(d.getMonth() + 1) + "-" + two(d.getDate())
               + " " + two(d.getHours()) + "h" + two(d.getMinutes())
    }
    function safeName() {
        var n = nameInput.text.replace(/[\/\n\r]/g, "-").trim().replace(/^\.+/, "")
        return n || defaultName()
    }

    // ── Step 1: agent ──────────────────────────────────────────────────────────
    function choose(i) {
        if (step !== "agent" || !checked) return
        selected = i
        var a = agents[i], s = status[a.id]
        message = ""
        if (s === "missing") { message = Lang.trf("%1 is not installed.", a.by); return }
        agentIndex = i
        Quickshell.execDetached(["sh", "-c", 'printf %s "$1" > "$2"', "sh", a.id, agentFile])
        if (s === "ok") toName()
        else signIn()
    }

    function signIn() {
        step = "login"
        login.command = ["kitty", "--class", "lecture-login", "-T", Lang.trf("Sign in to %1", agent.name),
                         here + "/agents.sh", "login", agent.id]
        login.running = true
        loginPoll.start()
    }

    function signedIn() {
        loginPoll.stop()
        if (login.running) login.signal(15)
        Quickshell.execDetached(["notify-send", "-a", "Lecture notes", "-i", "audio-input-microphone",
                                 Lang.trf("Signed in to %1", agent.name), Lang.tr("Now name your notes.")])
        toName()
    }

    function toName() {
        step = "name"
        nameInput.text = defaultName()
        focusTimer.restart()
    }

    // ── Step 2 → 3: start ──────────────────────────────────────────────────────
    function start() {
        if (step !== "name") return
        var d = new Date()
        jobDir = cacheDir + "/" + d.getFullYear() + two(d.getMonth() + 1) + two(d.getDate()) + "-"
                 + two(d.getHours()) + two(d.getMinutes()) + two(d.getSeconds())
        var job = JSON.stringify({ agent: agent.id, name: safeName(), outdir: outDir })
        nameInput.focus = false
        step = "starting"
        prepare.command = ["sh", "-c", 'mkdir -p "$1" && printf %s "$2" > "$1/job.json" && pactl get-source-volume @DEFAULT_SOURCE@',
                           "sh", jobDir, job]
        prepare.running = true
    }

    function record() {
        levels = Array(barCount).fill(0)
        clipped = []
        recError = ""
        recorder.command = ["ffmpeg", "-nostdin", "-hide_banner", "-nostats", "-loglevel", "info",
            "-f", "pulse", "-i", "default",
            "-af", "highpass=f=90,aresample=16000,aformat=channel_layouts=mono,asetnsamples=n=1600:p=0,"
                 + "astats=metadata=1:reset=1:measure_overall=RMS_level+Peak_level:measure_perchannel=none,"
                 + "ametadata=mode=print",
            "-c:a", "libopus", "-b:a", "32k", "-application", "voip", "-y", jobDir + "/audio.ogg"]
        recorder.running = true
        inhibitor.running = true
        startedAt = Date.now()
        elapsed = 0
        step = "recording"
    }

    function readLevel(line) {
        var m = line.match(/Overall\.(RMS|Peak)_level=(-?[\d.]+|-inf)/)
        if (!m) return
        var db = m[2] === "-inf" ? -100 : parseFloat(m[2])
        if (m[1] === "RMS") {
            var l = levels.slice(1)
            l.push(Math.max(0, Math.min(1, (db + 64) / 60)))
            levels = l
            publish()
        } else {
            gain(db > -0.5)
        }
    }

    function gain(clip) {
        var c = clipped.slice(-9)
        c.push(clip)
        clipped = c
        if (volume <= 15 || Date.now() - lastGainChange < 1500) return
        if (c.filter(x => x).length >= 4) {
            volume = Math.max(15, volume - 8)
            lastGainChange = Date.now()
            clipped = []
            Quickshell.execDetached(["pactl", "set-source-volume", "@DEFAULT_SOURCE@", volume + "%"])
        }
    }

    // ── Step 4: stop ───────────────────────────────────────────────────────────
    function stop() {
        if (step !== "recording") return
        step = "saving"
        // SIGINT: ffmpeg closes the file properly.
        recorder.signal(2)
        saveGuard.start()
    }

    function finished(code) {
        inhibitor.running = false
        saveGuard.stop()
        if (origVolume >= 0 && volume !== origVolume)
            Quickshell.execDetached(["pactl", "set-source-volume", "@DEFAULT_SOURCE@", origVolume + "%"])
        var seconds = Math.round((Date.now() - startedAt) / 1000)
        if (step === "recording" && seconds < 2) {
            // ffmpeg died at once: no microphone.
            Quickshell.execDetached(["notify-send", "-a", "Lecture notes", "-i", "dialog-error", "-u", "critical",
                                     Lang.tr("Recording failed"), recError || Lang.trf("ffmpeg stopped (code %1).", code)])
            Quickshell.execDetached(["rm", "-rf", jobDir])
        } else {
            Quickshell.execDetached(["setsid", "-f", here + "/process.sh", jobDir])
        }
        quit()
    }

    function cancel() {
        if (step === "login") { loginPoll.stop(); if (login.running) login.signal(15) }
        quit()
    }

    // Focused items must lose focus before the windows go: Quickshell 0.3.2 / Qt 6.12
    // segfaults destroying a focused item.
    function quit() {
        nameInput.focus = false
        agentKeys.focus = false
        step = "quitting"
        quitTimer.start()
    }
    Timer { id: quitTimer; interval: 150; onTriggered: Qt.quit() }

    // ── State for latto's recording chip (latto-island/components/LectureChip.qml) ──
    FileView {
        id: chipState
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/lecture-notes.json"
        atomicWrites: false      // keeps latto's file watch on the same inode
        printErrors: false
    }
    function publish() {
        chipState.setText(JSON.stringify({ step: pillOpen ? step : "idle", startedAt: startedAt, at: Date.now(), levels: levels }))
    }
    onStepChanged: publish()
    // Also while silent/saving: latto hides the chip if the updates stop for 4 s.
    Timer { interval: 1000; repeat: true; running: app.pillOpen; onTriggered: app.publish() }

    // ── Processes ──────────────────────────────────────────────────────────────
    Process {
        id: statusProc
        running: true
        command: [app.here + "/agents.sh", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                var s = {}
                this.text.trim().split("\n").forEach(l => { var p = l.split(" "); if (p.length === 2) s[p[0]] = p[1] })
                app.status = s
                app.checked = true
                if (app.step === "login" && s[app.agent.id] === "ok") app.signedIn()
            }
        }
    }
    Timer {
        id: loginPoll
        interval: 2000
        repeat: true
        onTriggered: if (!statusProc.running) statusProc.running = true
    }
    Process {
        id: login
        onExited: {
            // Terminal closed: one last look, then back to the choice if still signed out.
            if (app.step !== "login") return
            loginPoll.stop()
            lastCheck.running = true
        }
    }
    Process {
        id: lastCheck
        command: [app.here + "/agents.sh", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (app.step !== "login") return
                if (this.text.indexOf(app.agent.id + " ok") >= 0) { app.signedIn(); return }
                app.message = Lang.trf("Not signed in to %1.", app.agent.name)
                app.step = "agent"
                focusTimer.restart()
            }
        }
    }

    Process {
        id: prepare
        stdout: StdioCollector {
            onStreamFinished: {
                var m = this.text.match(/(\d+)%/)
                app.origVolume = m ? parseInt(m[1]) : -1
                app.volume = app.origVolume
            }
        }
        onExited: code => {
            if (code === 0) { app.record(); return }
            Quickshell.execDetached(["notify-send", "-a", "Lecture notes", "-i", "dialog-error",
                                     Lang.tr("Recording failed"), Lang.trf("Cannot write %1.", app.jobDir)])
            app.quit()
        }
    }

    Process {
        id: recorder
        // Levels come on stderr (ametadata logs at info level, unbuffered; a file on
        // stdout arrives in 32 KB bursts), next to the errors.
        stderr: SplitParser {
            onRead: data => {
                if (data.indexOf("lavfi.astats.") >= 0) app.readLevel(data)
                else if (/error|fail|cannot|no such/i.test(data)) app.recError = data.trim()
            }
        }
        onExited: code => app.finished(code)
    }
    // Keeps the laptop awake (hypridle's sleep, suspend-then-hibernate) while recording.
    // The screen still locks and turns off; the lid still suspends.
    Process {
        id: inhibitor
        command: ["systemd-inhibit", "--what=sleep", "--who=Lecture notes", "--why=Recording a class",
                  "--mode=block", "sleep", "infinity"]
    }
    // If ffmpeg does not end within 5 s of the stop, it is killed (the Ogg file stays readable).
    Timer { id: saveGuard; interval: 5000; onTriggered: recorder.signal(9) }

    Timer {
        interval: 1000
        repeat: true
        running: app.step === "recording"
        onTriggered: app.elapsed = Math.round((Date.now() - app.startedAt) / 1000)
    }

    FileView {
        path: app.agentFile
        printErrors: false
        onLoaded: {
            var i = app.agents.findIndex(a => a.id === text().trim())
            if (i >= 0) { app.selected = i; app.agentIndex = i }
        }
    }

    // ── Theme (same source as the other panels and the latto bar) ──────────────
    QtObject {
        id: theme
        property var data: ({})
        readonly property var qs: data.quickshell || ({})
        readonly property var latto: data.latto || ({})
        readonly property color fg: qs.foreground || "#dfeaeb"
        readonly property color accent: qs.color5 || "#B7ABB1"
        readonly property color muted: qs.color8 || "#9ca3a4"
        readonly property color card: qs.card || "#09090d"
        readonly property color onAccent: data.onAccent || "#0b0b0f"
        readonly property color red: "#ff453a"
        readonly property color green: "#a6e3a1"
        readonly property color bar: latto.bar || "#08080a"
        function tint(c, a) { return Qt.alpha(c, a) }
    }
    FileView {
        path: app.home + "/.config/themes/current.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { theme.data = JSON.parse(text()) } catch (e) {} }
    }

    IpcHandler {
        target: "lecture"
        // SUPER+SHIFT+R again: cancels the setup, or stops the recording.
        function activate(): void {
            if (app.step === "recording") app.stop()
            else if (app.step === "agent" || app.step === "name" || app.step === "login") app.cancel()
        }
        function stop(): void { app.stop() }
        // Scripting/tests: pick an agent, then start with a file name.
        function pick(id: string): void { var i = app.agents.findIndex(a => a.id === id); if (i >= 0) app.choose(i) }
        function begin(name: string): void { if (app.step === "name") { nameInput.text = name; app.start() } }
        function status(): string { return app.step + " " + app.elapsed }
    }

    Timer { id: focusTimer; interval: 0; onTriggered: app.step === "name" ? nameInput.forceActiveFocus() : agentKeys.forceActiveFocus() }

    component Label: Text {
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 13
        color: theme.fg
        textFormat: Text.PlainText
    }

    component Button: Rectangle {
        id: button
        property string text: ""
        readonly property bool hovered: area.containsMouse
        property color fill: theme.tint(theme.fg, hovered ? 0.14 : 0.07)
        property color textColor: theme.fg
        signal clicked()
        implicitWidth: caption.implicitWidth + 30
        implicitHeight: 38
        radius: 11
        color: fill
        Behavior on color { ColorAnimation { duration: 120 } }
        Label { id: caption; anchors.centerIn: parent; text: button.text; font.bold: true; color: button.textColor }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: button.clicked() }
    }

    // ── Setup panel (centered glass card, like the other Quickshell panels) ────
    PanelWindow {
        id: setup
        visible: app.setupOpen
        screen: Quickshell.screens.find(s => Hyprland.focusedMonitor && s.name === Hyprland.focusedMonitor.name) || Quickshell.screens[0]
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-glass"
        WlrLayershell.keyboardFocus: app.setupOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        onVisibleChanged: if (visible) focusTimer.restart()

        Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.3 }
        MouseArea { anchors.fill: parent; onClicked: app.cancel() }

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: 36 + 3 * 150 + 2 * 12
            height: 330
            radius: 20
            color: theme.tint(theme.card, 0.72)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.1)
            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Rectangle {
                        implicitWidth: 40; implicitHeight: 40; radius: 12
                        color: theme.tint(theme.red, 0.18)
                        Label { anchors.centerIn: parent; text: "\u{F036C}"; color: theme.red; font.pixelSize: 20 }
                    }
                    ColumnLayout {
                        spacing: 2
                        Label { text: Lang.tr("Lecture notes"); font.pixelSize: 15; font.bold: true }
                        Label {
                            text: app.step === "name" ? Lang.tr("Name your notes file") : Lang.tr("Which AI writes your notes?")
                            color: theme.muted; font.pixelSize: 11
                        }
                    }
                    Item { Layout.fillWidth: true }
                    Label { text: Lang.tr("Esc to cancel"); color: theme.muted; font.pixelSize: 11 }
                }

                // Agent choice
                Item {
                    id: agentKeys
                    visible: app.step === "agent"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Keys.onPressed: event => {
                        var n = app.agents.length
                        event.accepted = true
                        if (event.key === Qt.Key_Escape) app.cancel()
                        else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) app.selected = (app.selected + 1) % n
                        else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) app.selected = (app.selected + n - 1) % n
                        else if (event.isAutoRepeat) return
                        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) app.choose(app.selected)
                        else if (event.modifiers === Qt.NoModifier) {
                            var t = event.text.toUpperCase()
                            var i = app.agents.findIndex(a => a.key === t)
                            if (i < 0 && t >= "1" && t <= "3") i = parseInt(t) - 1
                            if (i >= 0) app.choose(i)
                        }
                    }

                    Row {
                        anchors.fill: parent
                        spacing: 12
                        Repeater {
                            model: app.agents
                            Rectangle {
                                id: tile
                                required property var modelData
                                required property int index
                                readonly property bool active: index === app.selected
                                readonly property string agentState: app.status[modelData.id] || ""
                                width: (agentKeys.width - 24) / 3
                                height: agentKeys.height
                                radius: 15
                                color: active ? theme.tint(modelData.color, 0.18) : Qt.rgba(1, 1, 1, tileArea.containsMouse ? 0.08 : 0.05)
                                border.width: active ? 1 : 0
                                border.color: theme.tint(modelData.color, 0.7)
                                opacity: agentState === "missing" ? 0.45 : 1
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 9
                                    Image {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        source: "file://" + app.iconDir + "/" + tile.modelData.id + ".svg"
                                        sourceSize: Qt.size(52, 52)
                                        width: 52; height: 52
                                        smooth: true
                                    }
                                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: tile.modelData.name; font.pixelSize: 15; font.bold: true }
                                    Row {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        spacing: 6
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 7; height: 7; radius: 3.5
                                            color: tile.agentState === "ok" ? theme.green : tile.agentState === "missing" ? theme.red : theme.muted
                                        }
                                        Label {
                                            text: !app.checked ? Lang.tr("Checking…")
                                                : tile.agentState === "ok" ? Lang.tr("Signed in")
                                                : tile.agentState === "missing" ? Lang.tr("Not installed")
                                                : Lang.tr("Sign in needed")
                                            color: theme.muted; font.pixelSize: 11
                                        }
                                    }
                                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: tile.modelData.key; color: theme.tint(theme.fg, 0.35); font.pixelSize: 10 }
                                }
                                MouseArea {
                                    id: tileArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: app.selected = tile.index
                                    onClicked: app.choose(tile.index)
                                }
                            }
                        }
                    }
                }

                // File name
                ColumnLayout {
                    visible: app.step === "name"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 12

                    RowLayout {
                        spacing: 10
                        Image {
                            source: "file://" + app.iconDir + "/" + app.agent.id + ".svg"
                            sourceSize: Qt.size(22, 22)
                            Layout.preferredWidth: 22; Layout.preferredHeight: 22
                        }
                        Label { text: Lang.trf("%1 will write the notes", app.agent.name); color: theme.muted }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 52
                        radius: 14
                        color: Qt.rgba(1, 1, 1, 0.05)
                        border.width: 1
                        border.color: theme.tint(app.agent.color, nameInput.activeFocus ? 0.75 : 0.25)
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 10
                            Label { text: "\u{F0219}"; color: theme.muted; font.pixelSize: 17 }
                            TextInput {
                                id: nameInput
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                verticalAlignment: TextInput.AlignVCenter
                                color: theme.fg
                                selectionColor: theme.tint(app.agent.color, 0.45)
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 14
                                selectByMouse: true
                                clip: true
                                maximumLength: 120
                                onActiveFocusChanged: if (activeFocus) selectAll()
                                onAccepted: app.start()
                                Keys.onEscapePressed: { app.message = ""; app.step = "agent"; focusTimer.restart() }
                            }
                            Label { text: ".md"; color: theme.muted }
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        elide: Text.ElideMiddle
                        text: Lang.trf("Saved to %1", app.shortPath(app.outDir) + "/" + (nameInput.text.trim() || "…") + ".md")
                        color: theme.muted; font.pixelSize: 11
                    }
                    Item { Layout.fillHeight: true }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Button { text: Lang.tr("Back"); onClicked: { app.message = ""; app.step = "agent"; focusTimer.restart() } }
                        Item { Layout.fillWidth: true }
                        Button {
                            text: "\u{F044A}  " + Lang.tr("Start recording")
                            fill: hovered ? Qt.lighter(theme.red, 1.12) : theme.red
                            textColor: "#ffffff"
                            onClicked: app.start()
                        }
                    }
                }

                Label {
                    visible: app.step === "agent"
                    Layout.fillWidth: true
                    text: app.message || Lang.tr("←→ or C G X, then Enter  ·  signing in opens the browser")
                    color: app.message ? theme.red : theme.muted
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }
        }
    }
}
