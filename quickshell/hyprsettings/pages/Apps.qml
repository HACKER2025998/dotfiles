import QtQuick
import "../components"
import "../services"
import "../island/theme"
import "../i18n"

Page {
    id: page
    title: Lang.tr("Default Apps")
    subtitle: Lang.tr("Which app opens a link, a folder, an image, a video, a PDF…")

    property var cats: []
    property var autostart: []
    readonly property var icons: ({ browser: "\u{F059F}", files: "\u{F024B}", images: "\u{F02E9}", video: "\u{F0567}", audio: "\u{F075A}",
                                    pdf: "\u{F0226}", text: "\u{F0219}", archive: "\u{F05C4}", mail: "\u{F01EE}" })
    readonly property var colors: ({ browser: "#0a84ff", files: "#64d2ff", images: "#ff9f0a", video: "#ff375f", audio: "#ff2d55",
                                     pdf: "#ff453a", text: "#8e8e93", archive: "#a2845e", mail: "#0a84ff" })

    function load() {
        Sh.run(["python3", "-I", Sh.appDir + "/bin/apps.py", "list"], out => { try { page.cats = JSON.parse(out) } catch (e) {} })
        Sh.script('for f in "$HOME"/.config/autostart/*.desktop; do [ -f "$f" ] || continue; n=$(grep -m1 "^Name=" "$f" | cut -d= -f2-); h=$(grep -qiE "^(Hidden=true|X-GNOME-Autostart-enabled=false)" "$f" && echo off || echo on); printf "%s\\t%s\\t%s\\n" "$f" "$n" "$h"; done', [], out => {
            page.autostart = out.split("\n").filter(l => l).map(l => { const f = l.split("\t"); return { path: f[0], name: f[1] || f[0].split("/").pop(), on: f[2] === "on" } })
        })
    }
    function setAutostart(a, on) {
        Sh.script(on ? 'sed -i "/^Hidden=/d; /^X-GNOME-Autostart-enabled=/d" "$1"' : 'grep -q "^Hidden=" "$1" && sed -i "s/^Hidden=.*/Hidden=true/" "$1" || sed -i "/^\\[Desktop Entry\\]/a Hidden=true" "$1"', [a.path], () => page.load())
    }
    Component.onCompleted: load()

    Group {
        Repeater {
            model: page.cats
            delegate: SRow {
                required property var modelData
                label: Lang.tr(modelData.label)
                icon: page.icons[modelData.id] || "\u{F003B}"
                iconColor: page.colors[modelData.id] || "#8e8e93"
                Combo {
                    width: 280
                    options: modelData.candidates
                    current: modelData.current
                    onPicked: v => Sh.run(["python3", "-I", Sh.appDir + "/bin/apps.py", "set", modelData.id, v], () => page.load())
                }
            }
        }
    }

    Group {
        title: Lang.tr("Apps opened at login") + " (~/.config/autostart)"
        footer: page.autostart.length === 0 ? Lang.tr("None. Desktop programs (bar, wallpaper…) start from hypr/lua/startup.lua.") : Lang.tr("Desktop programs start from hypr/lua/startup.lua.")
        Repeater {
            model: page.autostart
            delegate: SRow {
                required property var modelData
                label: modelData.name
                hint: modelData.path.split("/").pop()
                Toggle { checked: modelData.on; onToggled: v => page.setAutostart(modelData, v) }
            }
        }
    }
}
