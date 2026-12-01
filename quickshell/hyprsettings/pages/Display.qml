import QtQuick
import "../components"
import "../services"
import "../island/services" as L
import "../island/theme"
import "../i18n"

Page {
    id: page
    title: Lang.tr("Display")
    subtitle: Lang.tr("Brightness, night light and connected screens (projector, second screen).")

    property var monitors: []
    property string mode: "extend"
    property string side: "right"
    property real scale: 1
    property bool applying: false

    function load() {
        Sh.run(["hyprctl", "monitors", "all", "-j"], out => { try { page.monitors = JSON.parse(out) } catch (e) {} })
        Sh.run(["head", "-1", Sh.home + "/.config/hypr/lua/monitor_mode.lua"], out => {
            const m = out.match(/mode=(\w+)/), s = out.match(/side=(\w+)/), sc = out.match(/scale=([\d.]+)/)
            if (m) page.mode = m[1]; if (s) page.side = s[1]; if (sc) page.scale = parseFloat(sc[1])
        })
    }
    function apply(m, s, sc) {
        page.applying = true
        Sh.run([Sh.home + "/.config/hypr/UserScripts/MonitorMode.sh", m, "--side", s, "--scale", String(sc)], (o, code, err) => {
            page.applying = false
            if (code !== 0) Sh.notify(Lang.tr("Display"), (err || o).trim().split("\n").pop())
            load()
        })
    }
    function setTemp(t) {
        LattoConfig.set("nightLightTemperature", Math.round(t))
        if (L.NightLight.active)
            Sh.script('pkill -x hyprsunset; sleep 0.2; setsid -f hyprsunset -t "$1" >/dev/null 2>&1', [String(Math.round(t))])
    }

    Component.onCompleted: load()
    Timer { interval: 4000; running: true; repeat: true; onTriggered: page.load() }

    Group {
        title: Lang.tr("Brightness")
        SRow {
            visible: L.Brightness.available
            label: Lang.tr("Built-in display")
            icon: "\u{F00DF}"
            iconColor: "#ff9f0a"
            Slide {
                from: 1; to: 100; stepSize: 1; suffix: " %"
                sliderWidth: 300
                value: Math.round(L.Brightness.level * 100)
                onMoved: v => L.Brightness.set(v / 100)
            }
        }
        SRow {
            label: Lang.tr("Night light")
            hint: Lang.tr("Makes the screen warmer (less blue) to rest your eyes.")
            icon: "\u{F0594}"
            iconColor: "#ff9f0a"
            Toggle { checked: L.NightLight.active; onToggled: v => L.NightLight.setActive(v) }
        }
        SRow {
            label: Lang.tr("Night light warmth")
            hint: Lang.tr("The lower the number, the more orange the screen.")
            Slide {
                from: 2500; to: 6000; stepSize: 100; suffix: " K"
                sliderWidth: 260
                value: LattoConfig.get("nightLightTemperature")
                onCommitted: v => page.setTemp(v)
            }
        }
    }

    Group {
        title: Lang.tr("Connected screens")
        Repeater {
            model: page.monitors
            delegate: SRow {
                required property var modelData
                label: modelData.name + (modelData.name.startsWith("eDP") ? "  ·  " + Lang.tr("laptop screen") : "")
                hint: (modelData.description || "") + (modelData.disabled ? " · " + Lang.tr("off") : "  ·  " + Lang.trf("%1×%2 at %3 Hz · scale %4", modelData.width, modelData.height, Math.round(modelData.refreshRate), modelData.scale))
                icon: modelData.name.startsWith("eDP") ? "\u{F0322}" : "\u{F0379}"
                iconColor: modelData.disabled ? "#636366" : "#5e5ce6"
                Value { text: modelData.focused ? Lang.tr("Active") : "" }
            }
        }
    }

    Group {
        title: Lang.tr("Arrangement")
        footer: Lang.tr("Same as the projection panel (SUPER+SHIFT+P). The wallpaper follows automatically.")
        SRow {
            label: Lang.tr("Mode")
            Segmented {
                options: [{ label: Lang.tr("Extend"), value: "extend" }, { label: Lang.tr("Mirror"), value: "duplicate" },
                          { label: Lang.tr("External only"), value: "external" }, { label: Lang.tr("Laptop only"), value: "laptop" }]
                current: page.mode
                enabled: !page.applying
                onPicked: v => page.apply(v, page.side, page.scale)
            }
        }
        SRow {
            label: Lang.tr("Second screen position")
            enabled: page.mode === "extend"
            Segmented {
                options: [{ label: Lang.tr("Left"), value: "left" }, { label: Lang.tr("Right"), value: "right" },
                          { label: Lang.tr("Above"), value: "up" }, { label: Lang.tr("Below"), value: "down" }]
                current: page.side
                enabled: !page.applying
                onPicked: v => page.apply(page.mode, v, page.scale)
            }
        }
        SRow {
            label: Lang.tr("Text and window size (scale)")
            hint: Lang.tr("1 = normal. Higher = everything is bigger.")
            Segmented {
                options: [1, 1.25, 1.5, 1.75, 2].map(s => ({ label: Lang.french ? String(s).replace(".", ",") : String(s), value: s }))
                current: page.scale
                enabled: !page.applying
                onPicked: v => page.apply(page.mode, page.side, v)
            }
        }
        SRow {
            label: Lang.tr("Fine arrangement (nwg-displays)")
            hint: Lang.tr("Drag screens, resolution, refresh rate.")
            clickable: true
            onClicked: Sh.detached(["nwg-displays"])
            Value { text: "›" }
        }
    }
}
