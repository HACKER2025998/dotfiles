import QtQuick
import Quickshell
import "../components"
import "../services"
import "../island/theme"
import "../i18n"

Page {
    id: page
    title: Lang.tr("System")
    subtitle: Lang.tr("About this computer, updates and storage.")

    property var info: ({})
    property var mounts: []
    property string uptime: ""
    property var memBytes: []
    property int updates: -1
    property bool checking: false

    function load() {
        Sh.run(["sh", Sh.home + "/.config/quickshell/scripts/sysinfo.sh"], out => {
            const o = {}, m = []
            for (const line of out.split("\n")) {
                const i = line.indexOf("=")
                if (i < 0) continue
                const k = line.slice(0, i), v = line.slice(i + 1)
                if (k === "mount") m.push(v.split("|"))
                else if (!(k in o)) o[k] = v
            }
            if (!page) return
            page.info = o; page.mounts = m
        })
        Sh.script("uptime -p | sed 's/^up //'; free -b | awk '/Mem:/ {print $2\" \"$3}'", [], out => {
            if (!page) return
            const l = out.trim().split("\n")
            page.uptime = l[0] || ""
            const mm = (l[1] || "").split(" ")
            if (mm.length === 2) page.memBytes = [mm[1], mm[0]]
        })
    }
    function gib(b) { return (parseFloat(b) / 1073741824).toFixed(1) + " " + Lang.tr("GB") }
    function checkUpdates() {
        page.checking = true
        Sh.script("(checkupdates 2>/dev/null; command -v paru >/dev/null && paru -Qua 2>/dev/null || command -v yay >/dev/null && yay -Qua 2>/dev/null) | grep -c .", [], out => {
            if (!page) return
            page.checking = false
            page.updates = parseInt(out.trim()) || 0
        })
    }
    Component.onCompleted: { load(); checkUpdates() }

    Group {
        title: Lang.tr("This computer")
        SRow { label: Lang.tr("Name"); Value { text: page.info.host || "…" } }
        SRow { label: Lang.tr("Model"); Value { text: (page.info.vendor || "") + " " + (page.info.family || "") } }
        SRow { label: Lang.tr("Processor"); Value { text: page.info.cpu || "…" } }
        SRow { label: Lang.tr("Graphics"); Value { width: 380; text: page.info.gpu || "…" } }
        SRow { label: Lang.tr("Memory"); Value { text: page.memBytes.length ? Lang.trf("%1 used of %2", page.gib(page.memBytes[0]), page.gib(page.memBytes[1])) : "…" } }
        SRow { label: Lang.tr("System"); Value { text: (page.info.os || "") + " · " + Lang.tr("kernel") + " " + (page.info.kernel || "") } }
        SRow { label: Lang.tr("Desktop"); Value { text: page.info.wm || "Hyprland" } }
        SRow { label: Lang.tr("Up for"); Value { text: page.uptime } }
        SRow { label: Lang.tr("Installed packages"); Value { text: (page.info.packages || "…") + (page.info.flatpaks ? " + " + page.info.flatpaks + " flatpak" : "") } }
    }

    Group {
        title: Lang.tr("Updates")
        SRow {
            label: page.checking ? Lang.tr("Checking for updates…") : page.updates < 0 ? "—"
                : page.updates === 0 ? Lang.tr("The system is up to date") : page.updates === 1 ? Lang.tr("1 update available") : Lang.trf("%1 updates available", page.updates)
            hint: Lang.tr("Installed in a terminal (it asks for your password).")
            icon: "\u{F06B0}"
            iconColor: page.updates > 0 ? Theme.orange : Theme.green
            Row {
                spacing: 8
                Btn { text: Lang.tr("Check"); busy: page.checking; onClicked: page.checkUpdates() }
                Btn {
                    text: Lang.tr("Update")
                    kind: "primary"
                    enabled: page.updates !== 0
                    onClicked: Sh.detached(["kitty", "--class", "hyprsettings-update", "sh", "-c",
                        "if command -v paru >/dev/null; then paru -Syu; elif command -v yay >/dev/null; then yay -Syu; else sudo pacman -Syu; fi; echo; read -p '" + Lang.tr("Press Enter to close… ").replace(/'/g, "") + "' x"])
                }
            }
        }
    }

    Group {
        title: Lang.tr("Storage")
        Repeater {
            model: page.mounts
            delegate: SRow {
                required property var modelData
                readonly property real total: parseFloat(modelData[1])
                readonly property real used: parseFloat(modelData[2])
                label: modelData[0]
                hint: modelData[3] + " · " + Lang.trf("%1 used of %2", page.gib(used), page.gib(total))
                icon: "\u{F02CA}"
                iconColor: used / total > 0.9 ? Theme.red : "#8e8e93"
                Rectangle {
                    width: 200; height: 8; radius: 4
                    color: Theme.surfaceRaised
                    Rectangle {
                        width: parent.width * Math.min(1, parent.parent.used / parent.parent.total)
                        height: parent.height; radius: 4
                        color: parent.parent.used / parent.parent.total > 0.9 ? Theme.red : Theme.accent
                    }
                }
            }
        }
    }

    Group {
        title: Lang.tr("Tools")
        SRow {
            label: Lang.tr("System monitor")
            hint: Lang.tr("Live processor, memory and processes.")
            clickable: true
            onClicked: Sh.detached(["sh", "-c", "command -v btop >/dev/null && exec kitty btop || exec kitty top"])
            Value { text: "›" }
        }
        SRow {
            label: Lang.tr("Detailed info (SUPER+I)")
            clickable: true
            onClicked: Sh.detached(["qs", "-p", Sh.home + "/.config/quickshell", "ipc", "call", "sysinfo", "toggle"])
            Value { text: "›" }
        }
    }
}
