//@ pragma AppId yt-dlp-gui

import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "i18n"

// Small yt-dlp window: paste a link, pick an audio format, follow the progress.
// Files go to ~/Music. Opened by ../scripts/ytdl.sh (SUPER+Y or the "yt-dlp" launcher entry).
// Its own Quickshell instance: nothing runs once the window is closed. Closing it during a
// download lets the download finish in the background, then notifies and exits.
ShellRoot {
    id: app

    readonly property string home: Quickshell.env("HOME")
    // YTDL_GUI_DIR overrides the destination (used for tests).
    readonly property string musicDir: Quickshell.env("YTDL_GUI_DIR") || home + "/Music"
    readonly property string tempDir: home + "/.cache/yt-dlp-gui"
    readonly property string stateFile: home + "/.cache/yt-dlp-gui.format"

    readonly property var formats: [
        { id: "mp3", name: "MP3", note: "plays everywhere" },
        { id: "m4a", name: "M4A", note: "Apple, small" },
        { id: "opus", name: "Opus", note: "best quality" },
        { id: "flac", name: "FLAC", note: "large file" }
    ]
    property int format: 0
    // Cover art in opus/flac files needs python-mutagen.
    property bool hasMutagen: false

    // idle | busy | done | error
    property string state: "idle"
    property string title: ""
    property string stage: ""
    property string detail: ""
    property string errorText: ""
    property string lastFile: ""
    property real progress: 0          // 0..1, -1 when unknown (conversion, lookup)
    property int index: 1
    property int count: 1
    property int saved: 0
    property bool cancelled: false
    readonly property bool busy: state === "busy"

    function validUrl(u) { return /^https?:\/\/\S+$/.test(u) }

    function setFormat(i) {
        if (busy) return
        format = (i + formats.length) % formats.length
        Quickshell.execDetached(["sh", "-c", 'printf %s "$1" > "$2"', "sh", formats[format].id, stateFile])
    }

    function start() {
        var url = input.text.trim()
        if (busy) return
        if (!validUrl(url)) {
            state = "error"
            errorText = url === "" ? Lang.tr("Paste a link first.") : Lang.tr("That is not a link (it must start with https://).")
            return
        }
        var fmt = formats[format].id
        var cmd = ["setsid", "yt-dlp", "--ignore-config", "--no-playlist", "--encoding", "utf-8",
                   "-x", "--audio-format", fmt, "--audio-quality", "0", "--embed-metadata",
                   "-P", "home:" + musicDir, "-P", "temp:" + tempDir, "-o", "%(title)s.%(ext)s",
                   "--no-simulate", "--progress", "--newline",
                   "--progress-template", "download:@P|%(progress._percent_str)s|%(progress._total_bytes_str,progress._total_bytes_estimate_str)s|%(progress._speed_str)s|%(progress._eta_str)s",
                   "--progress-template", "postprocess:@C|%(progress.postprocessor)s",
                   "--print", "before_dl:@T|%(playlist_index|1)s|%(n_entries|1)s|%(title)s",
                   "--print", "after_move:@F|%(filepath)s"]
        if (fmt === "mp3" || fmt === "m4a" || hasMutagen)
            cmd.push("--embed-thumbnail", "--convert-thumbnails", "jpg")
        cmd.push("--", url)

        state = "busy"; title = Lang.tr("Looking up the video…"); stage = Lang.tr("Connecting to YouTube")
        detail = ""; errorText = ""; lastFile = ""; progress = -1
        index = 1; count = 1; saved = 0; cancelled = false
        job.command = cmd
        job.running = true
    }

    function cancel() {
        if (!busy) return
        cancelled = true
        // setsid made yt-dlp a group leader: this also stops its ffmpeg.
        Quickshell.execDetached(["kill", "-TERM", "--", "-" + job.processId])
    }

    function clean(s) { s = (s || "").trim(); return s === "NA" || s.startsWith("Unknown") ? "" : s }

    function readLine(line) {
        var p = line.trim().split("|")
        if (p[0] === "@T") {
            index = parseInt(p[1]) || 1
            count = parseInt(p[2]) || 1
            title = p.slice(3).join("|")
            stage = Lang.tr("Downloading"); progress = 0; detail = ""
        } else if (p[0] === "@P") {
            var pct = parseFloat(p[1])
            progress = isNaN(pct) ? -1 : pct / 100
            stage = Lang.tr("Downloading")
            var eta = clean(p[4])
            detail = [clean(p[2]), clean(p[3]), eta ? Lang.trf("%1 left", eta) : ""].filter(s => s).join("  ·  ")
        } else if (p[0] === "@C") {
            if (p[1] === "MoveFiles") return
            progress = -1; detail = ""
            stage = p[1] === "ExtractAudio" ? Lang.trf("Converting to %1", formats[format].name)
                  : p[1] === "ThumbnailsConvertor" ? Lang.tr("Preparing the cover")
                  : p[1] === "EmbedThumbnail" ? Lang.tr("Adding the cover")
                  : Lang.tr("Finishing")
        } else if (p[0] === "@F") {
            lastFile = p.slice(1).join("|")
            saved += 1
        }
    }

    function finish(code) {
        if (cancelled) {
            state = "idle"
        } else if (saved > 0) {
            state = "done"
            progress = 1
            input.text = ""
        } else {
            state = "error"
            if (errorText === "") errorText = Lang.trf("yt-dlp stopped (code %1).", code)
        }
        if (window.visible) return
        // Window closed meanwhile: report, then leave.
        if (!cancelled)
            Quickshell.execDetached(["notify-send", "-a", "yt-dlp", "-i", "youtube-dl",
                state === "done" ? Lang.tr("Music downloaded") : Lang.tr("Download failed"),
                state === "done" ? (saved > 1 ? Lang.trf("%1 files in %2", saved, shortDir()) : fileName(lastFile)) : errorText])
        quit()
    }

    function fileName(path) { return path.slice(path.lastIndexOf("/") + 1) }
    function shortDir() { return musicDir.startsWith(home) ? "~" + musicDir.slice(home.length) : musicDir }

    // The link field must drop the focus first: Quickshell 0.3.2 / Qt 6.12.1 segfaults
    // while destroying a focused TextInput.
    function quit() {
        input.focus = false
        Qt.callLater(Qt.quit)
    }

    function prefill() {
        if (!busy && input.text === "") clipboard.running = true
    }

    Process {
        id: job
        stdout: SplitParser { onRead: data => app.readLine(data) }
        // yt-dlp prints the post-processing steps on stderr, next to the errors.
        stderr: SplitParser {
            onRead: data => {
                if (data.startsWith("ERROR:"))
                    app.errorText = data.slice(6).trim().replace(/^\[[^\]]+\]\s*([\w-]{6,}:\s*)?/, "")
                else app.readLine(data)
            }
        }
        onExited: code => app.finish(code)
    }

    // A YouTube link already in the clipboard is filled in.
    Process {
        id: clipboard
        command: ["wl-paste", "--no-newline", "--type", "text"]
        stdout: StdioCollector {
            onStreamFinished: {
                var t = this.text.trim()
                if (input.text === "" && app.validUrl(t) && /(youtube\.com|youtu\.be)\//.test(t)) {
                    input.text = t
                    input.selectAll()
                }
            }
        }
    }

    Process {
        running: true
        command: ["python3", "-c", "import mutagen"]
        onExited: code => app.hasMutagen = code === 0
    }

    FileView {
        path: app.stateFile
        printErrors: false
        onLoaded: {
            var i = app.formats.findIndex(f => f.id === text().trim())
            if (i >= 0) app.format = i
        }
    }

    // Colors of the current desktop theme, as the shell's Theme.qml reads them.
    QtObject {
        id: theme
        property var data: ({})
        readonly property var qs: data.quickshell || ({})
        readonly property color fg: qs.foreground || "#dfeaeb"
        readonly property color accent: qs.color5 || "#B7ABB1"
        readonly property color muted: qs.color8 || "#9ca3a4"
        readonly property color card: qs.card || "#09090d"
        readonly property color onAccent: data.onAccent || "#0b0b0f"
        readonly property color red: data.red || "#e0787f"
        readonly property color green: "#a6e3a1"
        function tint(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
    }
    FileView {
        id: themeFile
        path: app.home + "/.config/themes/current.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { theme.data = JSON.parse(text()) } catch (e) {} }
    }

    IpcHandler {
        target: "ytdl"
        function show(): void { window.visible = true; app.prefill() }
        function download(url: string, format: string): void {
            if (app.busy) return
            var i = app.formats.findIndex(f => f.id === format)
            if (i >= 0) app.format = i
            input.text = url
            app.start()
        }
        function cancel(): void { app.cancel() }
        function status(): string {
            return [app.state, Math.round(app.progress * 100), app.stage, app.title, app.lastFile, app.errorText].join(" | ")
        }
    }

    component Label: Text {
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 13
        color: theme.fg
        textFormat: Text.PlainText
    }

    component Button: Rectangle {
        id: button
        property string text: ""
        property bool primary: false
        signal clicked()
        implicitWidth: caption.implicitWidth + 28
        implicitHeight: 34
        radius: 10
        color: primary ? (area.containsMouse ? Qt.lighter(theme.accent, 1.1) : theme.accent)
                       : theme.tint(theme.fg, area.containsMouse ? 0.14 : 0.07)
        Behavior on color { ColorAnimation { duration: 120 } }
        Label {
            id: caption
            anchors.centerIn: parent
            text: button.text
            font.bold: button.primary
            color: button.primary ? theme.onAccent : theme.fg
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
        }
    }

    FloatingWindow {
        id: window
        title: "yt-dlp"
        implicitWidth: 560
        implicitHeight: 460
        minimumSize: Qt.size(560, 460)
        color: "transparent"

        onVisibleChanged: {
            if (visible) input.forceActiveFocus()
            else if (!app.busy) app.quit()
        }
        Component.onCompleted: { input.forceActiveFocus(); app.prefill() }

        Rectangle {
            anchors.fill: parent
            color: theme.tint(theme.card, 0.82)

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 22
                spacing: 14

                // Header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14
                    Rectangle {
                        implicitWidth: 44
                        implicitHeight: 44
                        radius: 13
                        color: theme.tint(theme.accent, 0.2)
                        Label { anchors.centerIn: parent; text: "\u{F075A}"; color: theme.accent; font.pixelSize: 22 }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Label { text: Lang.tr("Download a song"); font.pixelSize: 16; font.bold: true }
                        Label { text: "yt-dlp  →  " + app.shortDir(); color: theme.muted; font.pixelSize: 11 }
                    }
                }

                // Link
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 50
                    radius: 14
                    color: theme.tint(theme.fg, 0.05)
                    border.width: 1
                    border.color: theme.tint(theme.accent, input.activeFocus ? 0.65 : 0.2)
                    opacity: app.busy ? 0.55 : 1
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 8
                        spacing: 10
                        Label { text: "\u{F0337}"; color: theme.muted; font.pixelSize: 17 }
                        TextInput {
                            id: input
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            verticalAlignment: TextInput.AlignVCenter
                            color: theme.fg
                            selectionColor: theme.tint(theme.accent, 0.4)
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 13
                            selectByMouse: true
                            clip: true
                            readOnly: app.busy
                            onTextEdited: if (app.state !== "idle" && !app.busy) app.state = "idle"
                            onAccepted: app.start()
                            Keys.onTabPressed: app.setFormat(app.format + 1)
                            Keys.onBacktabPressed: app.setFormat(app.format - 1)
                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !input.text
                                text: Lang.tr("Paste the YouTube link here")
                                color: theme.muted
                            }
                        }
                        Button {
                            visible: !app.busy
                            text: input.text ? "\u{F0156}" : Lang.tr("Paste")
                            onClicked: {
                                if (input.text) input.text = ""
                                else input.paste()
                                app.state = "idle"
                                input.forceActiveFocus()
                            }
                        }
                    }
                }

                // Format
                Row {
                    id: chips
                    Layout.fillWidth: true
                    spacing: 8
                    opacity: app.busy ? 0.55 : 1
                    Repeater {
                        model: app.formats
                        Rectangle {
                            id: chip
                            required property var modelData
                            required property int index
                            readonly property bool active: index === app.format
                            width: (chips.width - 8 * (app.formats.length - 1)) / app.formats.length
                            height: 52
                            radius: 12
                            color: active ? theme.tint(theme.accent, 0.22) : theme.tint(theme.fg, chipArea.containsMouse ? 0.1 : 0.05)
                            border.width: active ? 1 : 0
                            border.color: theme.tint(theme.accent, 0.7)
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Column {
                                anchors.centerIn: parent
                                spacing: 2
                                Label { anchors.horizontalCenter: parent.horizontalCenter; text: chip.modelData.name; font.bold: true; color: chip.active ? theme.accent : theme.fg }
                                Label { anchors.horizontalCenter: parent.horizontalCenter; text: Lang.tr(chip.modelData.note); color: theme.muted; font.pixelSize: 10 }
                            }
                            MouseArea {
                                id: chipArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { app.setFormat(chip.index); input.forceActiveFocus() }
                            }
                        }
                    }
                }

                // Status card: idle hint, progress, result or error
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 14
                    color: theme.tint(theme.fg, 0.04)

                    Column {
                        anchors.centerIn: parent
                        visible: app.state === "idle"
                        spacing: 8
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: "\u{F01DA}"; color: theme.muted; font.pixelSize: 28 }
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: app.cancelled ? Lang.tr("Download cancelled") : Lang.tr("Ready")
                            color: theme.muted
                        }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        visible: app.state !== "idle"
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            Label {
                                text: app.state === "done" ? "\u{F05E0}" : app.state === "error" ? "\u{F0028}" : "\u{F075A}"
                                color: app.state === "done" ? theme.green : app.state === "error" ? theme.red : theme.accent
                                font.pixelSize: 18
                            }
                            Label {
                                Layout.fillWidth: true
                                font.bold: true
                                elide: Text.ElideRight
                                text: app.state === "done" ? (app.saved > 1 ? Lang.trf("%1 files added", app.saved) : Lang.tr("Added to your music"))
                                    : app.state === "error" ? Lang.tr("Could not download")
                                    : app.stage
                            }
                            Label {
                                visible: app.busy
                                text: [app.count > 1 ? app.index + "/" + app.count : "",
                                       app.progress >= 0 ? Math.floor(app.progress * 100) + " %" : ""].filter(s => s).join("   ")
                                color: theme.accent
                                font.bold: true
                                font.pixelSize: 15
                            }
                        }

                        Label {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            color: app.state === "error" ? theme.red : theme.fg
                            text: app.state === "error" ? app.errorText
                                : app.state === "done" ? app.fileName(app.lastFile)
                                : app.title
                        }

                        // Progress bar; slides back and forth while the length is unknown.
                        Rectangle {
                            id: track
                            Layout.fillWidth: true
                            implicitHeight: 8
                            radius: 4
                            visible: app.busy
                            color: theme.tint(theme.fg, 0.1)
                            clip: true
                            Rectangle {
                                visible: app.progress >= 0
                                width: parent.width * Math.max(0, Math.min(1, app.progress))
                                height: parent.height
                                radius: 4
                                color: theme.accent
                                Behavior on width { NumberAnimation { duration: 150 } }
                            }
                            Rectangle {
                                visible: app.progress < 0
                                width: parent.width * 0.3
                                height: parent.height
                                radius: 4
                                color: theme.accent
                                SequentialAnimation on x {
                                    running: app.busy && app.progress < 0 && window.visible
                                    loops: Animation.Infinite
                                    NumberAnimation { from: 0; to: track.width * 0.7; duration: 900; easing.type: Easing.InOutSine }
                                    NumberAnimation { from: track.width * 0.7; to: 0; duration: 900; easing.type: Easing.InOutSine }
                                }
                            }
                        }

                        Label {
                            Layout.fillWidth: true
                            visible: app.busy
                            text: app.detail || " "
                            color: theme.muted
                            font.pixelSize: 11
                        }
                    }
                }

                // Actions
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Button {
                        text: "\u{F0770}  " + Lang.tr("Folder")
                        onClicked: Quickshell.execDetached(["xdg-open", app.musicDir])
                    }
                    Item { Layout.fillWidth: true }
                    Label { text: Lang.tr("Tab: format"); color: theme.muted; font.pixelSize: 10; visible: !app.busy }
                    Button {
                        primary: !app.busy
                        implicitWidth: 170
                        text: app.busy ? Lang.tr("Cancel") : "\u{F01DA}  " + Lang.tr("Download")
                        onClicked: app.busy ? app.cancel() : app.start()
                    }
                }
            }
        }
    }
}
