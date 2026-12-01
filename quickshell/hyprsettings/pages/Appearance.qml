import QtQuick
import "../components"
import "../services"
import "../island/theme"
import "../i18n"

Page {
    id: page
    title: Lang.tr("Appearance")
    subtitle: Lang.tr("Color theme, wallpaper, icons, cursor and dark mode.")

    property var themes: []
    property string currentTheme: ""
    property var walls: []
    property string currentWall: ""
    property var iconThemes: []
    property var cursorThemes: []
    property string iconTheme: ""
    property string cursorTheme: ""
    property int cursorSize: 24
    property string scheme: "prefer-dark"
    property string busyTheme: ""
    property string busyWall: ""
    property bool allWalls: false

    readonly property string bin: Sh.appDir + "/bin/"
    readonly property string thumbDir: Sh.home + "/.cache/wallpaper-thumbs-400"

    function load() {
        Sh.run([Sh.home + "/.config/themes/theme", "dump"], out => {
            let t = []
            try { t = JSON.parse(out) } catch (e) {}
            if (!t.some(x => x.name === "wallpaper"))
                t.push({ name: "wallpaper", label: "Wallpaper", base: "#101014", text: "#e6e6e6", surface0: "#26262c", surface1: "#3a3a41",
                         accent: "#7aa2f7", accent2: "#bb9af7", red: "#f7768e", green: "#9ece6a", yellow: "#e0af68" })
            page.themes = t
        })
        Sh.run([Sh.home + "/.config/themes/theme", "current"], out => page.currentTheme = out.trim())
        Sh.run(["find", Sh.home + "/Pictures/Wallpapers", "-maxdepth", "1", "-type", "f", "(", "-iname", "*.jpg", "-o", "-iname", "*.jpeg",
                "-o", "-iname", "*.png", "-o", "-iname", "*.webp", "-o", "-iname", "*.gif", ")", "!", "-name", ".*", "!", "-name", "tn_*"],
            out => page.walls = out.split("\n").filter(p => p).sort())
        Sh.run(["readlink", "-f", Sh.home + "/Pictures/wallpapers/Downloaded/walls/current"], out => page.currentWall = out.trim())
        Sh.script('for d in /usr/share/icons "$HOME/.local/share/icons" "$HOME/.icons"; do for t in "$d"/*/; do [ -f "$t/index.theme" ] || continue; n=$(basename "$t"); [ -d "$t/cursors" ] && echo "C $n"; [ -d "$t/cursors" ] && [ "$n" != Adwaita ] || echo "I $n"; done; done 2>/dev/null | sort -u', [], out => {
            const lines = out.split("\n")
            page.cursorThemes = lines.filter(l => l.startsWith("C ")).map(l => l.slice(2))
            page.iconThemes = lines.filter(l => l.startsWith("I ")).map(l => l.slice(2)).filter(n => !["default", "hicolor", "AdwaitaLegacy"].includes(n))
        })
        Sh.script("gsettings get org.gnome.desktop.interface icon-theme; gsettings get org.gnome.desktop.interface cursor-theme; gsettings get org.gnome.desktop.interface cursor-size; gsettings get org.gnome.desktop.interface color-scheme", [], out => {
            const l = out.split("\n").map(s => s.trim().replace(/^'|'$/g, ""))
            page.iconTheme = l[0]; page.cursorTheme = l[1]; page.cursorSize = parseInt(l[2]) || 24; page.scheme = l[3]
        })
    }
    function setTheme(name) {
        page.busyTheme = name
        Sh.run([Sh.home + "/.config/themes/theme", "set", name], (o, code, err) => {
            page.busyTheme = ""
            if (code !== 0) Sh.notify(Lang.tr("Theme"), (err || o).trim())
            page.currentTheme = name
        })
    }
    function setWall(p) {
        page.busyWall = p
        Sh.run([page.bin + "set-wallpaper.sh", p], () => { page.busyWall = ""; page.currentWall = p })
    }
    function look(what, val, size) { Sh.run([page.bin + "set-look.sh", what, String(val)].concat(size ? [String(size)] : []), () => page.load()) }

    Component.onCompleted: load()

    Group {
        title: Lang.tr("Color theme")
        footer: Lang.tr("Recolors the latto bar, the island, the panels, Qt/Dolphin apps and folders. “Wallpaper” takes its colors from the wallpaper.")
        Item {
            width: parent.width
            height: themeFlow.implicitHeight + 28
            Flow {
                id: themeFlow
                x: 14; y: 14
                width: parent.width - 28
                spacing: 12
                Repeater {
                    model: page.themes
                    delegate: Rectangle {
                        id: tcard
                        required property var modelData
                        readonly property bool on: page.currentTheme === modelData.name
                        width: 150; height: 96; radius: 12
                        color: modelData.base || "#111"
                        border.width: on ? 2.5 : 1
                        border.color: on ? (modelData.accent || Theme.accent) : Theme.border
                        Row {
                            x: 12; y: 14
                            spacing: 5
                            Repeater {
                                model: [tcard.modelData.accent, tcard.modelData.accent2, tcard.modelData.red, tcard.modelData.green, tcard.modelData.yellow, tcard.modelData.text]
                                delegate: Rectangle { required property var modelData; width: 16; height: 16; radius: 8; color: modelData || "gray" }
                            }
                        }
                        Rectangle { x: 12; y: 42; width: 90; height: 6; radius: 3; color: tcard.modelData.surface1 || "#333" }
                        Rectangle { x: 12; y: 52; width: 60; height: 6; radius: 3; color: tcard.modelData.surface0 || "#222" }
                        Text {
                            x: 12; y: 70
                            text: (tcard.modelData.label || tcard.modelData.name) + (page.busyTheme === tcard.modelData.name ? " …" : "")
                            color: tcard.modelData.text || "white"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: tcard.on ? Font.Bold : Font.Normal
                        }
                        Text {
                            visible: tcard.on
                            x: parent.width - 24; y: 68
                            text: "\u{F012C}"
                            color: tcard.modelData.accent || "white"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 15
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.setTheme(tcard.modelData.name) }
                    }
                }
            }
        }
    }

    Group {
        title: Lang.tr("Wallpaper") + "  ·  ~/Pictures/Wallpapers"
        Item {
            width: parent.width
            height: wallFlow.implicitHeight + 28
            Flow {
                id: wallFlow
                x: 14; y: 14
                width: parent.width - 28
                spacing: 10
                Repeater {
                    model: page.allWalls ? page.walls : page.walls.slice(0, 12)
                    delegate: Rectangle {
                        id: wcard
                        required property string modelData
                        readonly property bool on: page.currentWall === modelData
                        width: (wallFlow.width - 30) / 4
                        height: width * 0.6
                        radius: 10
                        color: Theme.surfaceRaised
                        border.width: on ? 2.5 : 0
                        border.color: Theme.accent
                        clip: true
                        Image {
                            anchors.fill: parent
                            anchors.margins: wcard.on ? 3 : 0
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 400
                            source: "file://" + page.thumbDir + "/" + Qt.md5(wcard.modelData) + ".jpg"
                            onStatusChanged: if (status === Image.Error && !String(source).endsWith(wcard.modelData.split("/").pop())) source = "file://" + wcard.modelData
                        }
                        Rectangle {
                            visible: page.busyWall === wcard.modelData
                            anchors.fill: parent
                            color: Qt.rgba(0, 0, 0, 0.5)
                            Text { anchors.centerIn: parent; text: "…"; color: "white"; font.pixelSize: 22 }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.setWall(wcard.modelData) }
                    }
                }
            }
        }
        SRow {
            visible: page.walls.length > 12
            label: page.allWalls ? Lang.tr("Show less") : Lang.trf("Show all %1 wallpapers", page.walls.length)
            clickable: true
            onClicked: page.allWalls = !page.allWalls
            Value { text: page.allWalls ? "▴" : "▾" }
        }
        SRow {
            label: Lang.tr("Open the wallpaper folder")
            clickable: true
            onClicked: Sh.detached(["xdg-open", Sh.home + "/Pictures/Wallpapers"])
            Value { text: "›" }
        }
    }

    Group {
        title: Lang.tr("Style")
        SRow {
            label: Lang.tr("App appearance")
            hint: Lang.tr("GTK/GNOME apps (Nautilus, GNOME settings…).")
            icon: "\u{F0594}"
            iconColor: "#1c1c1e"
            Segmented {
                options: [{ label: Lang.tr("Dark"), value: "prefer-dark" }, { label: Lang.tr("Light"), value: "default" }]
                current: page.scheme === "prefer-light" ? "default" : page.scheme
                onPicked: v => { page.scheme = v; page.look("scheme", v) }
            }
        }
        SRow {
            label: Lang.tr("Icons")
            hint: Lang.tr("For every app (GTK, Qt, KDE).")
            icon: "\u{F02E9}"
            iconColor: "#0a84ff"
            Combo { width: 240; options: page.iconThemes; current: page.iconTheme; onPicked: v => page.look("icons", v) }
        }
        SRow {
            label: Lang.tr("Pointer")
            icon: "\u{F01BF}"
            iconColor: "#8e8e93"
            Combo { width: 240; options: page.cursorThemes; current: page.cursorTheme; onPicked: v => page.look("cursor", v, page.cursorSize) }
        }
        SRow {
            label: Lang.tr("Pointer size")
            Segmented {
                options: [{ label: Lang.tr("Small"), value: 20 }, { label: Lang.tr("Normal"), value: 24 }, { label: Lang.tr("Large"), value: 32 }, { label: Lang.tr("Extra large"), value: 48 }]
                current: page.cursorSize
                onPicked: v => page.look("cursor", page.cursorTheme, v)
            }
        }
        SRow {
            label: Lang.tr("More GTK (nwg-look) and Qt (qt6ct) options")
            hint: Lang.tr("GTK window theme, fonts, Kvantum.")
            Row {
                spacing: 8
                Btn { text: "nwg-look"; onClicked: Sh.detached(["nwg-look"]) }
                Btn { text: "qt6ct"; onClicked: Sh.detached(["qt6ct"]) }
            }
        }
    }
}
