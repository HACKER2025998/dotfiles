pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Layout of the latto bar: ~/.config/latto/bar.json, read live by
// latto-bar/BarContent.qml (components/BarLayout.qml there).
Singleton {
    id: layout

    readonly property string path: Quickshell.env("HOME") + "/.config/latto/bar.json"

    readonly property var items: [
        { id: "workspaces", label: "Workspaces", icon: "\u{F056E}" },
        { id: "caffeine", label: "Keep awake (coffee)", icon: "\u{F0176}" },
        { id: "record", label: "Screen recording", icon: "\u{F044A}" },
        { id: "hotspot", label: "Personal hotspot (only while a device is connected)", icon: "\u{F0337}" },
        { id: "agents", label: "Agent activity", icon: "\u{F06A9}" },
        { id: "claude", label: "Claude Code", icon: "\u{F0B79}" },
        { id: "codex", label: "Codex", icon: "\u{F0B79}" },
        { id: "gemini", label: "Gemini CLI", icon: "\u{F0B79}" },
        { id: "tray", label: "App icons (tray)", icon: "\u{F0D6E}" },
        { id: "notifications", label: "Notifications", icon: "\u{F009A}" },
        { id: "network", label: "Wi-Fi / network", icon: "\u{F05A9}" },
        { id: "bluetooth", label: "Bluetooth", icon: "\u{F00AF}" },
        { id: "audio", label: "Sound", icon: "\u{F057E}" },
        { id: "battery", label: "Battery", icon: "\u{F0079}" },
        { id: "clock", label: "Clock", icon: "\u{F0150}" },
        { id: "settings", label: "Settings (this window)", icon: "\u{F0493}" },
        { id: "power", label: "Power menu", icon: "\u{F0425}" }
    ]
    readonly property var defaultLeft: ["workspaces", "caffeine", "record", "hotspot", "agents"]
    readonly property var defaultRight: ["claude", "codex", "gemini", "tray", "notifications", "network",
        "bluetooth", "audio", "battery", "clock", "settings", "power"]

    property var left: defaultLeft
    property var right: defaultRight
    property string clockFormat: "HH:mm"
    property bool batteryPercent: true

    function label(id) { const i = items.find(x => x.id === id); return i ? i.label : id }
    function icon(id) { const i = items.find(x => x.id === id); return i ? i.icon : "" }
    function hidden() { return items.map(i => i.id).filter(id => !left.includes(id) && !right.includes(id)) }
    function sideOf(id) { return left.includes(id) ? "left" : right.includes(id) ? "right" : "hidden" }

    // Put an item on a side ("left", "right" or "hidden"), at the end.
    function moveTo(id, side) {
        let l = left.filter(x => x !== id), r = right.filter(x => x !== id)
        if (side === "left") l.push(id)
        else if (side === "right") r.splice(r.includes("power") && id !== "power" ? r.indexOf("power") : r.length, 0, id)
        left = l; right = r
        save()
    }
    // Shift an item one place inside its side (delta -1 = towards the left).
    function shift(id, delta) {
        for (const side of ["left", "right"]) {
            const a = layout[side].slice()
            const i = a.indexOf(id)
            if (i < 0) continue
            const j = i + delta
            if (j < 0 || j >= a.length) return
            a.splice(i, 1); a.splice(j, 0, id)
            layout[side] = a
            save()
            return
        }
    }
    function setClock(fmt) { clockFormat = fmt; save() }
    function resetDefaults() { left = defaultLeft; right = defaultRight; clockFormat = "HH:mm"; save() }

    function save() {
        file.setText(JSON.stringify({ left: left, right: right, clockFormat: clockFormat }, null, 2) + "\n")
    }

    FileView {
        id: file
        path: layout.path
        printErrors: false
        onLoaded: {
            try {
                const o = JSON.parse(text())
                if (Array.isArray(o.left)) layout.left = o.left
                if (Array.isArray(o.right)) layout.right = o.right
                if (o.clockFormat) layout.clockFormat = o.clockFormat
            } catch (e) {}
        }
    }
}
