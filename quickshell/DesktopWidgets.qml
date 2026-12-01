import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import "i18n"

// macOS-style desktop widgets, top left of the screen, on workspace 1 only:
// the latest photo in ~/Pictures/Camera, the weather, the date, and Docker.
// They sit on the "bottom" layer (above the wallpaper, under every window) and
// slide away with workspace 1 when you switch, like they belong to it.
PanelWindow {
    id: desk

    required property var modelData
    screen: modelData

    readonly property int gap: 14
    readonly property int bigSide: 262
    readonly property int wideW: 304
    readonly property int smallW: (wideW - gap) / 2
    readonly property int rowH: (bigSide - gap) / 2
    readonly property string sans: Qt.application.font.family
    readonly property string glyphs: "JetBrainsMono Nerd Font"
    // Locale of the UI language (dates, day names).
    readonly property var fr: Qt.locale(Lang.french ? "fr_FR" : "en_US")

    // ---- workspace 1 only, sliding like the workspace ----------------------
    readonly property var hyprMonitor: Hyprland.monitorFor(modelData)
    readonly property bool onDesk: !!(hyprMonitor && hyprMonitor.activeWorkspace && hyprMonitor.activeWorkspace.id === 1)

    // In screen widths: 0 = in place, -1 = pushed off to the left with the
    // workspace (workspace 1 is the leftmost). While three fingers swipe, it
    // follows them; otherwise it slides to where workspace 1 is.
    property bool swiping: false
    property real swipeOffset: 0
    readonly property real offset: swiping ? swipeOffset : animated
    property real animated: onDesk ? 0 : -1
    Behavior on animated {
        enabled: !desk.swiping
        // Hyprland: workspaces slide, speed 4 (400 ms), bezier menu_decel (0.1, 1, 0, 1).
        NumberAnimation { duration: 400; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.1, 1, 0, 1, 1, 1] }
    }

    // ---- following a three-finger workspace swipe --------------------------
    // Same maths as Hyprland's swipe: gestures.workspace_swipe_distance = 400,
    // workspace_swipe_invert = true, so the workspace moves by
    // (sum of dx / 400) screen widths, at most one, with the fingers.
    readonly property real swipeDistance: 400
    property real swipeSum: 0
    // Where workspace 1 starts in this swipe: 0 (we are on it), -1 (it is the
    // workspace to the left of this one), or NaN (not part of this swipe).
    property real swipeBase: NaN

    function leftNeighbour(id) {
        var best = -1
        var all = Hyprland.workspaces.values
        for (var i = 0; i < all.length; i++) {
            var w = all[i]
            if (w.id > 0 && w.id < id && w.id > best && w.monitor === hyprMonitor) best = w.id
        }
        return best
    }

    function swipeLine(line) {
        var p = line.split(" ")
        if (p[0] === "begin") {
            var current = hyprMonitor && hyprMonitor.activeWorkspace ? hyprMonitor.activeWorkspace.id : -1
            swipeSum = 0
            swipeBase = Number(p[1]) !== 3 || !hyprMonitor || !hyprMonitor.focused ? NaN
                      : current === 1 ? 0
                      : leftNeighbour(current) === 1 ? -1 : NaN
            if (!isNaN(swipeBase)) {
                swipeOffset = animated
                swiping = true
            }
        } else if (p[0] === "update" && swiping) {
            swipeSum += Number(p[1])
            var f = Math.max(-1, Math.min(1, swipeSum / swipeDistance))
            // Workspace 1 has nothing on its left: Hyprland doesn't move it right.
            swipeOffset = swipeBase === 0 ? Math.min(0, f) : -1 + Math.max(0, f)
        } else if (p[0] === "end" && swiping) {
            // Hyprland switches (or not) as the fingers lift; give its event a
            // moment to arrive, then finish the slide from where the fingers left it.
            swipeEnd.restart()
        }
    }
    Timer {
        id: swipeEnd
        interval: 70
        onTriggered: {
            desk.animated = desk.swipeOffset   // start the slide from the fingers
            desk.swiping = false
            desk.animated = Qt.binding(() => desk.onDesk ? 0 : -1)
        }
    }

    Process {
        id: swipeWatch
        readonly property string dir: Quickshell.env("HOME") + "/.config/quickshell/scripts"
        // Builds the watcher the first time (or after the source changes), then runs it.
        command: ["sh", "-c", "cd \"$1\" && { [ swipe-watch -nt swipe-watch.c ] || cc -O2 -o swipe-watch swipe-watch.c -linput; } && exec ./swipe-watch", "sh", dir]
        running: true
        stdout: SplitParser { onRead: line => desk.swipeLine(line) }
        // Touchpad gone (suspend, unplug): try again a bit later.
        onExited: restartWatch.restart()
    }
    Timer { id: restartWatch; interval: 5000; onTriggered: swipeWatch.running = true }

    visible: offset > -1
    anchors { top: true; left: true }
    margins { top: 16; left: 22 }
    implicitWidth: bigSide + gap + wideW + 30
    implicitHeight: bigSide + 30
    exclusionMode: ExclusionMode.Normal   // below the bar, without reserving space
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-widgets"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: board }

    function run(cmd) { Quickshell.execDetached(cmd) }

    // A rounded glass card that lightens a little under the pointer.
    component Card: Rectangle {
        id: card
        property alias hovered: hover.hovered
        property bool clickable: true
        signal clicked()
        radius: 22
        color: Theme.cardTint(0.5)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, hover.hovered && clickable ? 0.2 : 0.1)
        Behavior on border.color { ColorAnimation { duration: 160 } }
        HoverHandler { id: hover; cursorShape: card.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor }
        TapHandler { id: tap; enabled: card.clickable; onTapped: card.clicked() }
        scale: tap.pressed ? 0.98 : 1
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
    }

    Item {
        id: board
        width: desk.bigSide + desk.gap + desk.wideW
        height: desk.bigSide
        transform: Translate { x: desk.offset * desk.screen.width }

        // ---- gallery: latest photo -------------------------------------
        Card {
            id: gallery
            width: desk.bigSide
            height: desk.bigSide
            color: Theme.cardTint(0.35)
            onClicked: if (photo.path) desk.run(["xdg-open", photo.path])

            QtObject {
                id: photo
                property string path: ""
                property real time: 0
            }
            Process {
                id: photoFinder
                command: ["sh", "-c", "find \"$HOME/Pictures/Camera\" -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.heic' \\) -printf '%T@\\t%p\\n' 2>/dev/null | sort -nr | head -n 1"]
                stdout: StdioCollector {
                    onStreamFinished: {
                        var line = text.trim()
                        if (!line) { photo.path = ""; return }
                        var tab = line.indexOf("\t")
                        photo.time = parseFloat(line.slice(0, tab)) * 1000
                        photo.path = line.slice(tab + 1)
                    }
                }
            }
            Timer { interval: 15000; repeat: true; running: desk.onDesk; triggeredOnStart: true; onTriggered: if (!photoFinder.running) photoFinder.running = true }

            ClippingRectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: parent.radius - 1
                color: "transparent"

                Image {
                    id: shot
                    anchors.fill: parent
                    source: photo.path ? "file://" + photo.path : ""
                    sourceSize: Qt.size(desk.bigSide * 2, desk.bigSide * 2)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                    mipmap: true
                    opacity: status === Image.Ready ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 400 } }
                    scale: gallery.hovered ? 1.04 : 1
                    Behavior on scale { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
                }
                // Caption over a soft shade.
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 70
                    visible: photo.path !== ""
                    gradient: Gradient {
                        GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.55) }
                    }
                }
            }
            Column {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: 16
                spacing: 1
                Text {
                    text: photo.path ? Lang.tr("Photos") : Lang.tr("No photos")
                    color: "white"
                    font.family: desk.sans
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
                Text {
                    visible: photo.path !== ""
                    text: photo.time ? new Date(photo.time).toLocaleString(desk.fr, "d MMMM · HH:mm") : ""
                    color: Qt.rgba(1, 1, 1, 0.78)
                    font.family: desk.sans
                    font.pixelSize: 11
                }
            }
        }

        // ---- weather ----------------------------------------------------
        Card {
            id: weather
            x: desk.bigSide + desk.gap
            width: desk.wideW
            height: desk.rowH
            onClicked: desk.run(["kitty", "--class", "weather", "--hold", "sh", "-c", "curl -s 'https://wttr.in/?lang=" + Lang.code + "&F'"])

            property var wx: null
            readonly property var now: wx ? wx.current_condition[0] : null
            readonly property bool night: { var h = clock.date.getHours(); return h < 6 || h >= 19 }
            gradient: Gradient {
                GradientStop { position: 0; color: weather.night ? Qt.rgba(0.13, 0.19, 0.36, 0.88) : Qt.rgba(0.27, 0.53, 0.86, 0.88) }
                GradientStop { position: 1; color: weather.night ? Qt.rgba(0.06, 0.09, 0.2, 0.88) : Qt.rgba(0.14, 0.33, 0.66, 0.88) }
            }

            function glyph(code, isNight) {
                code = parseInt(code)
                if (code === 113) return isNight ? "󰖔" : "󰖙"
                if (code === 116) return isNight ? "󰼱" : "󰖕"
                if (code === 119 || code === 122) return "󰖐"
                if ([143, 248, 260].indexOf(code) >= 0) return "󰖑"
                if ([200, 386, 389, 392, 395].indexOf(code) >= 0) return "󰖓"
                if ([299, 302, 305, 308, 356, 359].indexOf(code) >= 0) return "󰖖"
                if ([176, 263, 266, 281, 284, 293, 296, 311, 314, 353].indexOf(code) >= 0) return "󰖗"
                return "󰖘"   // snow, sleet, ice
            }
            function glyphColor(g) {
                return g === "󰖙" ? "#ffd60a" : g === "󰖕" ? "#ffe066" : g === "󰖓" ? "#ffd60a" : "white"
            }
            // The next six 3-hour slots from now, today then tomorrow.
            readonly property var hours: {
                if (!wx) return []
                var out = [], h = clock.date.getHours()
                for (var d = 0; d < 2 && out.length < 6; d++) {
                    var day = wx.weather[d]
                    if (!day) break
                    for (var i = 0; i < day.hourly.length && out.length < 6; i++) {
                        var t = parseInt(day.hourly[i].time) / 100
                        if (d === 0 && t + 3 <= h) continue
                        out.push({ label: out.length === 0 ? Lang.tr("Now") : (Lang.french ? t + "h" : t + ":00"), temp: day.hourly[i].tempC,
                                   icon: glyph(day.hourly[i].weatherCode, t < 6 || t >= 19) })
                    }
                }
                return out
            }

            Process {
                id: weatherFetch
                command: ["curl", "-s", "-m", "15", "https://wttr.in/?format=j1&lang=" + Lang.code]
                stdout: StdioCollector {
                    onStreamFinished: {
                        try { weather.wx = JSON.parse(text); weatherTimer.interval = 1800000 }
                        catch (e) { weatherTimer.interval = 300000 }   // offline: try again in 5 min
                    }
                }
            }
            Timer { id: weatherTimer; interval: 1800000; repeat: true; running: true; triggeredOnStart: true; onTriggered: if (!weatherFetch.running) weatherFetch.running = true }

            Column {
                x: 16
                y: 12
                spacing: -2
                Text {
                    text: weather.wx ? weather.wx.nearest_area[0].areaName[0].value : Lang.tr("Weather")
                    color: "white"
                    font.family: desk.sans
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
                Text {
                    text: weather.now ? weather.now.temp_C + "°" : "--"
                    color: "white"
                    font.family: desk.sans
                    font.pixelSize: 34
                    font.weight: Font.Light
                }
            }
            Column {
                anchors.right: parent.right
                anchors.rightMargin: 16
                y: 12
                spacing: 2
                Text {
                    anchors.right: parent.right
                    readonly property string g: weather.now ? weather.glyph(weather.now.weatherCode, weather.night) : ""
                    text: g
                    color: weather.glyphColor(g)
                    font.family: desk.glyphs
                    font.pixelSize: 16
                }
                Text {
                    anchors.right: parent.right
                    text: weather.now ? (Lang.french && weather.now.lang_fr ? weather.now.lang_fr[0].value : weather.now.weatherDesc[0].value) : ""
                    color: "white"
                    font.family: desk.sans
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
                Text {
                    anchors.right: parent.right
                    text: weather.wx ? Lang.tr("H:") + weather.wx.weather[0].maxtempC + "°  " + Lang.tr("L:") + weather.wx.weather[0].mintempC + "°" : ""
                    color: Qt.rgba(1, 1, 1, 0.85)
                    font.family: desk.sans
                    font.pixelSize: 11
                }
            }
            Row {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 14
                anchors.bottomMargin: 10
                Repeater {
                    model: weather.hours
                    delegate: Column {
                        required property var modelData
                        width: (desk.wideW - 28) / 6
                        spacing: 1
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.label; color: Qt.rgba(1, 1, 1, 0.8); font.family: desk.sans; font.pixelSize: 9 }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.icon; color: weather.glyphColor(modelData.icon); font.family: desk.glyphs; font.pixelSize: 13 }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.temp + "°"; color: "white"; font.family: desk.sans; font.pixelSize: 11; font.weight: Font.Medium }
                    }
                }
            }
        }

        // ---- calendar: today and this week ------------------------------
        Card {
            id: calendar
            x: weather.x
            y: desk.rowH + desk.gap
            width: desk.smallW
            height: desk.rowH
            onClicked: desk.run(["kitty", "--class", "calendar", "--hold", "cal", "-3", "-m"])

            SystemClock { id: clock; precision: SystemClock.Minutes }
            readonly property date today: clock.date
            // Monday of this week.
            readonly property date monday: {
                var d = new Date(today.getFullYear(), today.getMonth(), today.getDate())
                d.setDate(d.getDate() - (d.getDay() + 6) % 7)
                return d
            }

            Column {
                x: 14
                y: 11
                spacing: -3
                Text {
                    text: calendar.today.toLocaleDateString(desk.fr, "dddd").toUpperCase()
                    color: "#ff453a"
                    font.family: desk.sans
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.letterSpacing: 0.4
                }
                Text {
                    text: calendar.today.getDate()
                    color: Theme.foreground
                    font.family: desk.sans
                    font.pixelSize: 30
                    font.weight: Font.Normal
                }
                Text {
                    text: calendar.today.toLocaleDateString(desk.fr, "MMMM yyyy")
                    color: Theme.muted
                    font.family: desk.sans
                    font.pixelSize: 11
                    topPadding: 2
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                spacing: 1
                Repeater {
                    model: 7
                    delegate: Column {
                        required property int index
                        readonly property date day: new Date(calendar.monday.getFullYear(), calendar.monday.getMonth(), calendar.monday.getDate() + index)
                        readonly property bool isToday: day.getDate() === calendar.today.getDate() && day.getMonth() === calendar.today.getMonth()
                        width: 17
                        spacing: 1
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: (Lang.french ? ["L", "M", "M", "J", "V", "S", "D"] : ["M", "T", "W", "T", "F", "S", "S"])[index]
                            color: Theme.muted
                            font.family: desk.sans
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                        }
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 16
                            height: 16
                            radius: 8
                            color: parent.isToday ? "#ff453a" : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: parent.parent.day.getDate()
                                color: parent.parent.isToday ? "white" : index >= 5 ? Theme.muted : Theme.foreground
                                font.family: desk.sans
                                font.pixelSize: 9
                                font.weight: parent.parent.isToday ? Font.Bold : Font.Normal
                            }
                        }
                    }
                }
            }
        }

        // ---- docker -----------------------------------------------------
        Card {
            id: dockerCard
            x: weather.x + desk.smallW + desk.gap
            y: calendar.y
            width: desk.smallW
            height: desk.rowH
            clickable: false   // the full Docker manager is "Docker" in the app launcher (Super+D)

            property bool daemon: false
            property int total: 0
            property int up: 0
            property int paused: 0
            property int images: 0

            // Only asks Docker when the service is already running, so the
            // widget never wakes it up through its socket.
            Process {
                id: dockerProbe
                command: ["sh", "-c", "systemctl is-active --quiet docker.service || exit 3; docker ps -a --format '{{.State}}' 2>/dev/null; echo \"images $(docker images -q 2>/dev/null | wc -l)\""]
                stdout: StdioCollector {
                    onStreamFinished: {
                        var lines = text.trim().split("\n").filter(l => l)
                        var t = 0, u = 0, p = 0, img = 0
                        for (var i = 0; i < lines.length; i++) {
                            var l = lines[i]
                            if (l.startsWith("images ")) { img = parseInt(l.slice(7)) || 0; continue }
                            t++
                            if (l === "running") u++
                            else if (l === "paused") p++
                        }
                        dockerCard.total = t; dockerCard.up = u; dockerCard.paused = p; dockerCard.images = img
                    }
                }
                onExited: code => dockerCard.daemon = code === 0
            }
            Timer { interval: 8000; repeat: true; running: desk.onDesk; triggeredOnStart: true; onTriggered: if (!dockerProbe.running) dockerProbe.running = true }

            Row {
                x: 14
                y: 12
                spacing: 6
                Text {
                    text: "󰡨"
                    color: "#2496ed"
                    font.family: desk.glyphs
                    font.pixelSize: 17
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: "Docker"
                    color: Theme.foreground
                    font.family: desk.sans
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 14
                y: 15
                visible: dockerCard.daemon
                text: dockerCard.images + " img"
                color: Theme.muted
                font.family: desk.sans
                font.pixelSize: 9
            }
            Row {
                x: 14
                y: 38
                spacing: 5
                Text {
                    text: dockerCard.daemon ? dockerCard.total : "–"
                    color: Theme.foreground
                    font.family: desk.sans
                    font.pixelSize: 28
                    font.weight: Font.Normal
                }
                Text {
                    anchors.baseline: parent.children[0].baseline
                    text: dockerCard.daemon ? Lang.tr("containers") : Lang.tr("service stopped")
                    color: Theme.muted
                    font.family: desk.sans
                    font.pixelSize: 11
                }
            }
            Column {
                x: 14
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 11
                spacing: 3
                visible: dockerCard.daemon
                Repeater {
                    model: [
                        { label: Lang.tr("running"), n: dockerCard.up, c: "#30d158" },
                        { label: Lang.tr("stopped"), n: dockerCard.total - dockerCard.up - dockerCard.paused, c: "#8e8e93" }
                    ]
                    delegate: Row {
                        required property var modelData
                        spacing: 6
                        Rectangle { width: 7; height: 7; radius: 3.5; color: modelData.c; anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            text: modelData.n + " " + modelData.label
                            color: Theme.foreground
                            opacity: 0.85
                            font.family: desk.sans
                            font.pixelSize: 11
                        }
                    }
                }
            }
        }
    }
}
