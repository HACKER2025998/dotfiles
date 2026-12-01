import QtQuick
import "../components"
import "../services"
import "../island/theme"
import "../i18n"

Page {
    id: page
    title: Lang.tr("Windows & Animations")
    subtitle: Lang.tr("Hyprland gaps, borders, corners, transparency, blur and animations. Every change applies right away and stays after a restart.")

    property var presets: []
    property string activePreset: ""
    readonly property string presetDir: Sh.home + "/.config/hypr/lua/animation_presets"

    function v(k, d) { return Hypr.value(k, d) }
    function loadPresets() {
        Sh.run(["sh", "-c", 'ls -1 "$1"; echo "--"; head -c 300 "$2" 2>/dev/null', "sh", presetDir, Sh.home + "/.config/hypr/lua/active_animations.lua"], out => {
            const parts = out.split("\n--\n")
            page.presets = parts[0].split("\n").filter(f => f.endsWith(".lua")).map(f => f.slice(0, -4))
            const m = (parts[1] || "").match(/[Pp]reset:?\s*(.+)/)
            page.activePreset = m ? m[1].trim() : ""
        })
    }
    // Same as hypr/scripts/Animations.sh: the preset becomes active_animations.lua, and the
    // previous one comes back if Hyprland reports an error. "" = settings.lua's animations.
    function setPreset(name) {
        Sh.script('a="$3"; b=$(mktemp); [ -f "$a" ] && cp "$a" "$b"; '
            + 'if [ -z "$1" ]; then rm -f "$a"; else { printf -- "-- Preset: %s\\n" "$1"; cat "$2/$1.lua"; } > "$a"; fi; '
            + 'hyprctl reload >/dev/null; if [ -n "$(hyprctl configerrors | grep -v "^ok$")" ]; then '
            + '[ -s "$b" ] && cp "$b" "$a" || rm -f "$a"; hyprctl reload >/dev/null; echo FAIL; fi; rm -f "$b"',
            [name, presetDir, Sh.home + "/.config/hypr/lua/active_animations.lua"], out => {
                if (out.includes("FAIL")) Sh.notify(Lang.tr(Lang.tr("Animations")), Lang.tr("This style does not load: the previous one is back."))
                else page.activePreset = name
                Hypr.refresh()
            })
    }
    Component.onCompleted: { Hypr.refresh(); loadPresets() }

    Group {
        title: Lang.tr("Spacing and borders")
        SRow {
            label: Lang.tr("Gap between windows")
            icon: "\u{F05AF}"
            iconColor: "#64d2ff"
            Slide {
                from: 0; to: 30; suffix: " px"
                value: page.v("general.gaps_in", 4)
                onCommitted: x => Hypr.set("general.gaps_in", Math.round(x))
            }
        }
        SRow {
            label: Lang.tr("Gap at the screen edge")
            Slide { from: 0; to: 60; suffix: " px"; value: page.v("general.gaps_out", 4); onCommitted: x => Hypr.set("general.gaps_out", Math.round(x)) }
        }
        SRow {
            label: Lang.tr("Border width")
            hint: Lang.tr("Floating windows keep their thin frame.")
            Slide { from: 0; to: 6; suffix: " px"; value: page.v("general.border_size", 0); onCommitted: x => Hypr.set("general.border_size", Math.round(x)) }
        }
        SRow {
            label: Lang.tr("Corner radius")
            Slide { from: 0; to: 30; suffix: " px"; value: page.v("decoration.rounding", 10); onCommitted: x => Hypr.set("decoration.rounding", Math.round(x)) }
        }
        SRow {
            label: Lang.tr("Resize by dragging the edge")
            Toggle { checked: page.v("general.resize_on_border", true); onToggled: x => Hypr.set("general.resize_on_border", x) }
        }
        SRow {
            label: Lang.tr("Window layout")
            hint: Lang.tr("Master: one large window and a stack. Dwindle: spiral split.")
            Segmented {
                options: [{ label: "Master", value: "master" }, { label: "Dwindle", value: "dwindle" }]
                current: page.v("general.layout", "master")
                onPicked: x => Hypr.set("general.layout", x)
            }
        }
    }

    Group {
        title: Lang.tr("Transparency and blur")
        SRow {
            label: Lang.tr("Active window opacity")
            Slide { from: 0.5; to: 1; stepSize: 0.01; decimals: 2; value: page.v("decoration.active_opacity", 1); onCommitted: x => Hypr.set("decoration.active_opacity", Math.round(x * 100) / 100) }
        }
        SRow {
            label: Lang.tr("Other windows opacity")
            Slide { from: 0.5; to: 1; stepSize: 0.01; decimals: 2; value: page.v("decoration.inactive_opacity", 0.9); onCommitted: x => Hypr.set("decoration.inactive_opacity", Math.round(x * 100) / 100) }
        }
        SRow {
            label: Lang.tr("Dim inactive windows")
            Toggle { checked: page.v("decoration.dim_inactive", false); onToggled: x => Hypr.set("decoration.dim_inactive", x) }
        }
        SRow {
            visible: page.v("decoration.dim_inactive", false)
            label: Lang.tr("Dim strength")
            Slide { from: 0; to: 0.6; stepSize: 0.01; decimals: 2; value: page.v("decoration.dim_strength", 0.1); onCommitted: x => Hypr.set("decoration.dim_strength", Math.round(x * 100) / 100) }
        }
        SRow {
            label: Lang.tr("Blur behind transparent windows")
            icon: "\u{F00B5}"
            iconColor: "#64d2ff"
            Toggle { checked: page.v("decoration.blur.enabled", true); onToggled: x => Hypr.set("decoration.blur.enabled", x) }
        }
        SRow {
            visible: page.v("decoration.blur.enabled", true)
            label: Lang.tr("Blur size")
            Slide { from: 1; to: 20; value: page.v("decoration.blur.size", 6); onCommitted: x => Hypr.set("decoration.blur.size", Math.round(x)) }
        }
        SRow {
            visible: page.v("decoration.blur.enabled", true)
            label: Lang.tr("Blur passes")
            hint: Lang.tr("More passes = smoother, but more work for the GPU.")
            Slide { from: 1; to: 6; value: page.v("decoration.blur.passes", 2); onCommitted: x => Hypr.set("decoration.blur.passes", Math.round(x)) }
        }
        SRow {
            label: Lang.tr("Window shadows")
            Toggle { checked: page.v("decoration.shadow.enabled", true); onToggled: x => Hypr.set("decoration.shadow.enabled", x) }
        }
    }

    Group {
        title: Lang.tr("Animations")
        SRow {
            label: Lang.tr("Animations")
            icon: "\u{F0D3C}"
            iconColor: "#bf5af2"
            Toggle { checked: page.v("animations.enabled", true); onToggled: x => Hypr.set("animations.enabled", x) }
        }
        SRow {
            label: Lang.tr("Animation style")
            hint: Lang.tr("Presets from hypr/lua/animation_presets. Hyprland reloads.")
            enabled: page.v("animations.enabled", true)
            Combo {
                width: 260
                options: [{ label: Lang.tr("Default (settings.lua)"), value: "" }].concat(page.presets)
                current: page.activePreset
                onPicked: x => page.setPreset(x)
            }
        }
    }

    Group {
        title: Lang.tr("Behavior")
        SRow {
            label: Lang.tr("Swallow the terminal")
            hint: Lang.tr("An app started from kitty takes the terminal's place.")
            Toggle { checked: page.v("misc.enable_swallow", true); onToggled: x => Hypr.set("misc.enable_swallow", x) }
        }
        SRow {
            label: Lang.tr("Focus windows that ask for it")
            Toggle { checked: page.v("misc.focus_on_activate", false); onToggled: x => Hypr.set("misc.focus_on_activate", x) }
        }
        SRow {
            label: Lang.tr("Back to the previous workspace")
            hint: Lang.tr("SUPER + the current workspace's number goes back to the previous one.")
            Toggle { checked: page.v("binds.workspace_back_and_forth", true); onToggled: x => Hypr.set("binds.workspace_back_and_forth", x) }
        }
    }

    Group {
        footer: Lang.trf("%1 setting(s) changed here, saved in hypr/lua/user_settings.lua.", Object.keys(Hypr.overrides).length)
        SRow {
            label: Lang.tr("Restore defaults")
            hint: Lang.tr("Clears every Hyprland setting made in this app (windows, keyboard, mouse).")
            Btn { text: Lang.tr("Reset"); kind: "danger"; enabled: Object.keys(Hypr.overrides).length > 0; onClicked: Hypr.reset(Object.keys(Hypr.overrides)) }
        }
    }
}
