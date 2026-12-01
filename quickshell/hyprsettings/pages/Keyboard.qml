import QtQuick
import "../components"
import "../services"
import "../i18n"
import "../island/theme"

Page {
    id: page
    title: Lang.tr("Keyboard")
    subtitle: Lang.tr("Layouts (AZERTY, QWERTY…), key repeat and options. SUPER+SPACE switches between layouts.")

    // Every layout and variant xkb knows: [{layout, variant, name}]
    property var catalog: []
    property string variantsRaw: ""
    property string query: ""
    property string activeKeymap: ""
    readonly property var layouts: String(Hypr.value("input.kb_layout", "us")).split(",").map(s => s.trim())
    readonly property var variants: {
        const v = String(page.variantsRaw).split(",").map(s => s.trim())
        return layouts.map((l, i) => v[i] || "")
    }
    readonly property string options: Hypr.value("input.kb_options", "")

    function nameOf(layout, variant) {
        const e = catalog.find(c => c.layout === layout && c.variant === variant)
        return e ? e.name : layout + (variant ? " (" + variant + ")" : "")
    }
    function save(entries) {
        if (entries.length === 0) return
        Hypr.set("input.kb_layout", entries.map(e => e.layout).join(","))
        const v = entries.map(e => e.variant).join(",")
        Hypr.set("input.kb_variant", /^,*$/.test(v) ? "" : v)
        page.variantsRaw = v
    }
    function entries() { return layouts.map((l, i) => ({ layout: l, variant: variants[i] || "" })) }
    function hasOpt(o) { return options.split(",").map(s => s.trim()).includes(o) }
    function setOpt(o, on, group) {
        let list = options.split(",").map(s => s.trim()).filter(s => s && !s.startsWith(group))
        if (on) list.push(o)
        Hypr.set("input.kb_options", list.join(","))
    }
    function load() {
        Sh.run(["sh", "-c", "awk '/^! layout/{s=1;next} /^! variant/{s=2;next} /^!/{s=0} s==1 && NF {l=$1; $1=\"\"; sub(/^ +/,\"\"); print l \"\\t\\t\" $0} s==2 && NF {v=$1; l=$2; sub(/:$/,\"\",l); $1=\"\"; $2=\"\"; sub(/^ +/,\"\"); print l \"\\t\" v \"\\t\" $0}' /usr/share/X11/xkb/rules/base.lst 2>/dev/null"], out => {
            page.catalog = out.split("\n").filter(l => l).map(l => { const f = l.split("\t"); return { layout: f[0], variant: f[1], name: f[2] } })
        })
        Sh.run(["hyprctl", "getoption", "input:kb_variant", "-j"], out => {
            try { const s = JSON.parse(out).str; page.variantsRaw = s === "[[EMPTY]]" ? "" : s } catch (e) {}
        })
        readKeymap()
    }
    function readKeymap() {
        Sh.script("hyprctl devices -j | jq -r '[.keyboards[] | select(.main)][0].active_keymap // .keyboards[0].active_keymap'", [], out => page.activeKeymap = out.trim())
    }
    Component.onCompleted: { Hypr.refresh(); load() }
    Timer { interval: 2000; running: true; repeat: true; onTriggered: page.readKeymap() }

    Group {
        title: Lang.tr("Layouts")
        footer: Lang.trf("The first one is used at startup. In use now: %1", page.activeKeymap || "…")
        Repeater {
            model: page.layouts.length
            delegate: SRow {
                required property int index
                readonly property string lay: page.layouts[index]
                readonly property string vari: page.variants[index]
                label: page.nameOf(lay, vari)
                hint: lay + (vari ? " · " + vari : "") + (index === 0 ? "  ·  " + Lang.tr("default") : "")
                icon: "\u{F030C}"
                iconColor: index === 0 ? "#0a84ff" : "#8e8e93"
                Row {
                    spacing: 8
                    Btn {
                        text: Lang.tr("Make default")
                        visible: index > 0
                        onClicked: { const e = page.entries(); const x = e.splice(index, 1)[0]; e.unshift(x); page.save(e) }
                    }
                    Btn {
                        text: Lang.tr("Remove")
                        kind: "danger"
                        enabled: page.layouts.length > 1
                        onClicked: { const e = page.entries(); e.splice(index, 1); page.save(e) }
                    }
                }
            }
        }
        SRow {
            label: Lang.tr("Switch layout now")
            Btn { text: Lang.tr("Next"); icon: "\u{F0453}"; onClicked: Sh.detached([Sh.home + "/.config/hypr/scripts/KbLayoutToggle.sh"]) }
        }
    }

    Group {
        title: Lang.trf("Add a layout (%1 available)", page.catalog.length)
        SRow {
            label: Lang.tr("Search")
            Field { width: 300; icon: "\u{F0349}"; placeholder: Lang.tr("French, Arabic, Dvorak, Bépo, Colemak…"); onTextChanged: page.query = text }
        }
        Repeater {
            model: page.query.trim().length < 2 ? [] : page.catalog.filter(c => (c.name + " " + c.layout + " " + c.variant).toLowerCase()
                .includes(page.query.trim().toLowerCase())).slice(0, 15)
            delegate: SRow {
                required property var modelData
                label: modelData.name
                hint: modelData.layout + (modelData.variant ? " · " + modelData.variant : "")
                clickable: true
                onClicked: { const e = page.entries(); if (!e.some(x => x.layout === modelData.layout && x.variant === modelData.variant)) { e.push({ layout: modelData.layout, variant: modelData.variant }); page.save(e) } }
                Btn { text: Lang.tr("Add"); icon: "\u{F0415}"; onClicked: parent.parent.clicked() }
            }
        }
    }

    Group {
        title: Lang.tr("Typing")
        SRow {
            label: Lang.tr("Delay until repeat")
            hint: Lang.tr("How long to hold a key before it repeats.")
            Slide { from: 150; to: 800; stepSize: 10; suffix: " ms"; value: Hypr.value("input.repeat_delay", 300); onCommitted: v => Hypr.set("input.repeat_delay", Math.round(v)) }
        }
        SRow {
            label: Lang.tr("Key repeat rate")
            Slide { from: 10; to: 80; suffix: " /s"; value: Hypr.value("input.repeat_rate", 50); onCommitted: v => Hypr.set("input.repeat_rate", Math.round(v)) }
        }
        SRow {
            label: Lang.tr("Num Lock on at startup")
            Toggle { checked: Hypr.value("input.numlock_by_default", false); onToggled: v => Hypr.set("input.numlock_by_default", v) }
        }
        Item {
            width: parent.width
            height: 54
            Field { x: 16; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 32; placeholder: Lang.tr("Try it here (keys, repeat, layout)…") }
        }
    }

    Group {
        title: Lang.tr("Options")
        SRow {
            label: Lang.tr("Caps Lock works as Shift Lock")
            Toggle { checked: page.hasOpt("caps:shiftlock"); onToggled: v => page.setOpt("caps:shiftlock", v, "caps:") }
        }
        SRow {
            label: Lang.tr("Caps Lock is Escape")
            hint: Lang.tr("Handy for vim.")
            Toggle { checked: page.hasOpt("caps:escape"); onToggled: v => page.setOpt("caps:escape", v, "caps:") }
        }
        SRow {
            label: Lang.tr("Alt + Shift switches layout")
            Toggle { checked: page.hasOpt("grp:alt_shift_toggle"); onToggled: v => page.setOpt("grp:alt_shift_toggle", v, "grp:") }
        }
        SRow {
            label: Lang.tr("Compose key on Right Alt")
            hint: Lang.tr("Type special characters (Compose ' e = é).")
            Toggle { checked: page.hasOpt("compose:ralt"); onToggled: v => page.setOpt("compose:ralt", v, "compose:") }
        }
        SRow {
            label: Lang.tr("Raw options (kb_options)")
            Value { width: 300; text: page.options || "—" }
        }
    }
}
