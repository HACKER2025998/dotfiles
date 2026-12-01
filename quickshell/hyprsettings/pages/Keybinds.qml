import QtQuick
import "../components"
import "../services"
import "../island/theme"
import "../i18n"

Page {
    id: page
    title: Lang.tr("Keybinds")
    subtitle: Lang.tr("Every Hyprland keyboard shortcut. Change the keys, turn a shortcut off, or create your own.")

    property var rows: []
    property var store: ({ literal: {}, custom: [], disabled: [], customNorm: [], disabledNorm: [] })
    property string q: ""
    property string category: "*"
    property var editing: null        // row being re-keyed
    property bool adding: false
    property string msg: ""
    property string msgKind: "info"
    property bool working: false
    readonly property string tool: Sh.appDir + "/bin/binds.py"

    function norm(keys) {
        const order = ["SUPER", "CTRL", "ALT", "SHIFT"], alias = { WIN: "SUPER", CONTROL: "CTRL", MOD4: "SUPER" }
        const mods = new Set(); let key = ""
        for (let p of keys.split("+").map(s => s.trim()).filter(s => s)) {
            const u = alias[p.toUpperCase()] || p.toUpperCase()
            if (order.includes(u)) mods.add(u); else key = p
        }
        return order.filter(m => mods.has(m)).join("+") + "|" + key.toLowerCase()
    }
    function load() {
        Sh.run(["python3", "-I", tool, "list"], out => {
            try { page.store = JSON.parse(out) } catch (e) {}
            Sh.run(["hyprctl", "binds", "-j"], out2 => {
                let raw = []
                try { raw = JSON.parse(out2) } catch (e) {}
                const seen = {}, list = []
                for (const b of raw) {
                    if (b.mouse && !/mouse/.test(b.key)) continue
                    const mods = [["SUPER", 64], ["CTRL", 4], ["ALT", 8], ["SHIFT", 1]].filter(m => b.modmask & m[1]).map(m => m[0])
                    let key = b.key
                    if (b.keycode >= 10 && b.keycode <= 19) key = String((b.keycode - 9) % 10)
                    else if (b.keycode > 0) key = "code:" + b.keycode
                    const n = mods.join("+") + "|" + b.key.toLowerCase()
                    const m = (b.description || "").match(/^([^:]+): (.+)$/)
                    const text = m ? m[2] : b.description || b.dispatcher.replace(/^HL\.Dispatcher\((.*)\)$/, "$1")
                    const id = n + "/" + text
                    if (seen[id]) continue
                    seen[id] = true
                    const lit = page.store.literal[n]
                    list.push({
                        category: m ? m[1] : "Other", text: text, keys: mods.concat([key.length === 1 ? key.toUpperCase() : key]),
                        norm: n, source: lit ? lit.keys : "", raw: mods.concat([b.keycode > 0 ? "code:" + b.keycode : b.key]).join(" + "), custom: page.store.customNorm.includes(n),
                        editable: !!lit || page.store.customNorm.includes(n)
                    })
                }
                page.rows = list
            })
        })
    }
    function run(args, done) {
        page.working = true
        Sh.run(["python3", "-I", tool].concat(args), out => {
            page.working = false
            let r = { ok: false, error: out }
            try { r = JSON.parse(out.trim().split("\n").pop()) } catch (e) {}
            page.msg = r.ok ? Lang.tr("Saved.") : page.errorText(r)
            page.msgKind = r.ok ? "ok" : "error"
            if (r.ok && done) done()
            page.load()
        })
    }
    // Errors from binds.py come with a code, so they can be shown in the UI language.
    function errorText(r) {
        switch (r.code) {
        case "taken": return Lang.trf("%1 is already used by: %2", r.keys, r.by)
        case "nokey": return Lang.tr("The key is missing.")
        case "nocommand": return Lang.tr("The command is missing.")
        case "notliteral": return Lang.tr("This shortcut is not written as-is in bindings.lua.")
        case "rejected": return Lang.tr("Hyprland rejected this change; the previous version is back:") + " " + (r.detail || "")
        default: return r.error || ""
        }
    }
    readonly property var categories: [{ label: Lang.tr("All"), value: "*" }]
        .concat([...new Set(rows.map(r => r.category))].sort().map(c => ({ label: Lang.tr(c), value: c })))
    readonly property var shown: rows.filter(r => (category === "*" || r.category === category)
        && (q === "" || (r.text + " " + r.category + " " + Lang.tr(r.category) + " " + r.keys.join(" ")).toLowerCase().includes(q.toLowerCase())))

    Component.onCompleted: load()

    Row {
        spacing: 10
        Field { id: search; width: 300; icon: "\u{F0349}"; placeholder: Lang.tr("Search shortcuts (e.g. screenshot, volume)"); onTextChanged: page.q = text }
        Combo { width: 200; options: page.categories; current: page.category; onPicked: v => page.category = v }
        Btn { text: Lang.tr("New shortcut"); icon: "\u{F0415}"; kind: "primary"; onClicked: { page.adding = true; page.editing = null } }
    }

    Note { text: page.msg; kind: page.msgKind }

    // ---- editor: change the keys of a bind
    Group {
        visible: page.editing !== null
        title: Lang.tr("Change keys")
        SRow {
            label: page.editing ? page.editing.text : ""
            hint: page.editing ? Lang.trf("Now: %1", page.editing.keys.join(" + ")) : ""
            icon: "\u{F0633}"
            iconColor: "#0a84ff"
        }
        SRow {
            label: Lang.tr("New keys")
            hint: Lang.tr("Click and press them, or type them (e.g. SUPER + SHIFT + U).")
            Row {
                spacing: 8
                KeyCapture { id: cap1; onComboChanged: txt1.text = combo }
                Field { id: txt1; width: 200; placeholder: "SUPER + …" }
            }
        }
        SRow {
            label: ""
            Row {
                spacing: 8
                Btn { text: Lang.tr("Cancel"); onClicked: page.editing = null }
                Btn {
                    text: Lang.tr("Save")
                    kind: "primary"
                    busy: page.working
                    enabled: txt1.text.trim() !== ""
                    onClicked: {
                        const e = page.editing
                        if (e.custom) {
                            const c = page.store.custom.find(b => page.norm(b.keys) === e.norm)
                            page.run(["remove", c.keys], () => page.run(["add", txt1.text, c.description, c.command], () => page.editing = null))
                        } else page.run(["rebind", e.source, txt1.text], () => page.editing = null)
                    }
                }
            }
        }
    }

    // ---- editor: new bind
    Group {
        visible: page.adding
        title: Lang.tr("New shortcut")
        footer: Lang.tr("The command runs as in a terminal. Examples: firefox · kitty -e btop · notify-send Hello")
        SRow {
            label: Lang.tr("Name")
            Field { id: nDesc; width: 360; placeholder: Lang.tr("Open Firefox") }
        }
        SRow {
            label: Lang.tr("Command")
            Field { id: nCmd; width: 360; placeholder: "firefox" }
        }
        SRow {
            label: Lang.tr("Keys")
            Row {
                spacing: 8
                KeyCapture { id: cap2; onComboChanged: nKeys.text = combo }
                Field { id: nKeys; width: 160; placeholder: "SUPER + …" }
            }
        }
        SRow {
            label: ""
            Row {
                spacing: 8
                Btn { text: Lang.tr("Cancel"); onClicked: page.adding = false }
                Btn {
                    text: Lang.tr("Add")
                    kind: "primary"
                    busy: page.working
                    enabled: nKeys.text.trim() !== "" && nCmd.text.trim() !== ""
                    onClicked: page.run(["add", nKeys.text, nDesc.text || nCmd.text, nCmd.text], () => { page.adding = false; nDesc.text = ""; nCmd.text = ""; nKeys.text = ""; cap2.combo = "" })
                }
            }
        }
    }

    Group {
        visible: page.store.disabled.length > 0
        title: Lang.tr("Turned off")
        Repeater {
            model: page.store.disabled
            delegate: SRow {
                required property string modelData
                label: modelData
                dim: true
                Btn { text: Lang.tr("Turn back on"); onClicked: page.run(["enable", modelData]) }
            }
        }
    }

    Group {
        title: page.shown.length === 1 ? Lang.tr("1 shortcut") : Lang.trf("%1 shortcuts", page.shown.length)
        Repeater {
            model: page.shown
            delegate: SRow {
                id: br
                required property var modelData
                label: modelData.text
                hint: Lang.tr(modelData.category) + (modelData.custom ? " · " + Lang.tr("added by you") : "")
                Row {
                    spacing: 6
                    Repeater {
                        model: br.modelData.keys
                        delegate: Rectangle {
                            required property string modelData
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(26, kc.implicitWidth + 12); height: 24; radius: 6
                            color: Theme.surfaceRaised
                            border.color: Theme.border
                            Text { id: kc; anchors.centerIn: parent; text: modelData; color: Theme.text; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                        }
                    }
                    Item { width: 6; height: 1 }
                    Btn {
                        text: Lang.tr("Edit")
                        enabled: br.modelData.editable
                        onClicked: { page.adding = false; cap1.combo = ""; txt1.text = ""; page.editing = br.modelData }
                    }
                    Btn {
                        text: br.modelData.custom ? Lang.tr("Delete") : Lang.tr("Turn off")
                        kind: br.modelData.custom ? "danger" : "normal"
                        onClicked: {
                            if (br.modelData.custom) {
                                const c = page.store.custom.find(b => page.norm(b.keys) === br.modelData.norm)
                                page.run(["remove", c.keys])
                            } else page.run(["disable", br.modelData.source || br.modelData.raw])
                        }
                    }
                }
            }
        }
    }
}
