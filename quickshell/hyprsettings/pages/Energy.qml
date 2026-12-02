import QtQuick
import Quickshell.Io
import Quickshell.Services.UPower
import "../components"
import "../services"
import "../island/theme"
import "../i18n"

// Energy: how the three power modes behave.
//  - System part (root, one pkexec): /etc/latto/power.conf, read by latto-powerd
//    (bin/power/latto-powerd; package power caps, efficiency cores, iGPU clock, auto saver).
//  - Desktop part (no password): ~/.config/hyprsettings-latto/powermode.conf,
//    read by hypr/scripts/PowerMode.sh when power-saver turns on.
Page {
    id: page
    title: Lang.tr("Energy")
    subtitle: Lang.tr("How the power modes save the battery, like Low Power Mode on a Mac.")

    readonly property var defaults: ({ AUTO_SAVER_PCT: 20, ECORES_ON_SAVER: 1, SAV_PL1_W: 9, SAV_PL2_W: 18,
                                       BAL_BAT_PL1_W: 15, BAL_BAT_PL2_W: 30, SAV_GPU_MHZ: 700 })
    property var sys: ({})          // values in /etc/latto/power.conf
    property var edit: ({})         // values shown (sys + unsaved changes)
    property bool installed: true
    property var state: ({})        // /run/latto-power/state.json
    property int dim: 20
    property bool effects: true
    property bool applying: false
    property string msg: ""
    property string msgArg: ""
    property string msgKind: "info"

    readonly property bool dirty: Object.keys(edit).some(k => edit[k] !== sys[k])
    readonly property string dataDir: Sh.dataDir
    readonly property string desktopConf: dataDir + "/powermode.conf"

    function val(k) { return edit[k] !== undefined ? edit[k] : defaults[k] }
    function put(k, v) { const e = Object.assign({}, edit); e[k] = Math.round(v); page.edit = e }

    function parseConf(text) {
        const o = Object.assign({}, defaults)
        for (const raw of (text || "").split("\n")) {
            const m = raw.match(/^\s*([A-Z_0-9]+)\s*=\s*"?(\d+)"?/)
            if (m && m[1] in defaults) o[m[1]] = parseInt(m[2])
        }
        return o
    }
    function profileName(p) {
        return Lang.tr(({ "power-saver": "Power saver", "balanced": "Balanced", "performance": "Performance" })[p] || p || "—")
    }
    function statusText() {
        if (!installed) return Lang.tr("Not installed yet: Apply installs it (asks for your password).")
        if (!state.profile) return "—"
        const parts = [profileName(state.profile)]
        parts.push(state.pl1 === "default" ? Lang.tr("no power cap") : Lang.trf("processor capped at %1 W", state.pl1))
        if (state.ecores) parts.push(Lang.tr("efficiency cores only"))
        if (state.auto) parts.push(Lang.tr("turned on by low battery"))
        return parts.join(" · ")
    }

    function saveDesktop() {
        Sh.script('mkdir -p "$1" && printf "SAVER_EFFECTS=%s\\nSAVER_DIM=%s\\n" "$3" "$4" > "$2"',
                  [dataDir, desktopConf, effects ? "1" : "0", String(dim)], () => {})
    }
    function apply() {
        if (val("SAV_PL2_W") < val("SAV_PL1_W") || val("BAL_BAT_PL2_W") < val("BAL_BAT_PL1_W")) {
            msg = "The burst limit must be at least the sustained limit."; msgArg = ""; msgKind = "error"
            return
        }
        applying = true
        const args = Object.keys(defaults).map(k => k + "=" + val(k))
        Sh.run(["pkexec", Sh.appDir + "/bin/power-apply.sh"].concat(args), (out, code, err) => {
            applying = false
            if (code === 0) { msg = "Saved."; msgArg = ""; msgKind = "ok" }
            else { msg = code === 126 || code === 127 ? "Cancelled (wrong password or window closed)." : "Not changed: %1"; msgArg = err.trim(); msgKind = "error" }
            confFile.reload(); checkInstalled(); stateTimer.restart()
        })
    }
    function checkInstalled() {
        Sh.script('[ -x /usr/local/lib/latto/latto-powerd ] && systemctl is-active -q latto-powerd', [], (o, code) => page.installed = code === 0)
    }

    Component.onCompleted: checkInstalled()

    FileView {
        id: confFile
        path: "/etc/latto/power.conf"
        printErrors: false
        onLoaded: { page.sys = page.parseConf(text()); page.edit = Object.assign({}, page.sys) }
        onLoadFailed: { page.sys = Object.assign({}, page.defaults); page.edit = Object.assign({}, page.defaults) }
    }
    FileView {
        id: deskFile
        path: page.desktopConf
        printErrors: false
        onLoaded: {
            const t = text()
            const d = t.match(/^SAVER_DIM=(\d+)/m), e = t.match(/^SAVER_EFFECTS=(\d)/m)
            if (d) page.dim = parseInt(d[1])
            if (e) page.effects = e[1] === "1"
        }
    }
    FileView {
        id: stateFile
        path: "/run/latto-power/state.json"
        printErrors: false
        onLoaded: { try { page.state = JSON.parse(text()) } catch (e) { page.state = ({}) } }
    }
    Timer { id: stateTimer; interval: 3000; running: true; repeat: true; triggeredOnStart: true; onTriggered: stateFile.reload() }

    Group {
        title: Lang.tr("Power mode")
        footer: Lang.tr("Balanced adapts by itself: full speed when plugged in, careful on battery. Power saver makes the battery last as long as possible.")
        SRow {
            label: Lang.tr("Profile")
            icon: "\u{F140B}"
            iconColor: "#30d158"
            Segmented {
                options: [{ label: Lang.tr("Power saver"), value: PowerProfile.PowerSaver }, { label: Lang.tr("Balanced"), value: PowerProfile.Balanced }]
                    .concat(PowerProfiles.hasPerformanceProfile ? [{ label: Lang.tr("Performance"), value: PowerProfile.Performance }] : [])
                current: PowerProfiles.profile
                onPicked: v => { PowerProfiles.profile = v; stateTimer.restart() }
            }
        }
        SRow {
            label: Lang.tr("Right now")
            hint: page.statusText()
            icon: "\u{F06A5}"
            iconColor: page.installed ? Theme.green : Theme.orange
            Value {
                readonly property var dev: UPower.displayDevice
                text: dev && UPower.onBattery && dev.changeRate > 0 ? dev.changeRate.toFixed(1) + " W" : (UPower.onBattery ? "—" : Lang.tr("plugged in"))
            }
        }
    }

    Group {
        title: Lang.tr("Automatic")
        footer: Lang.tr("On battery, power saver turns on by itself at this level, and your previous mode comes back when you plug in the charger.")
        SRow {
            label: Lang.tr("Turn on power saver at")
            icon: "\u{F0083}"
            iconColor: Theme.orange
            Slide {
                from: 0; to: 50; stepSize: 5
                value: page.val("AUTO_SAVER_PCT")
                format: v => v === 0 ? Lang.tr("Never") : Math.round(v) + " %"
                onCommitted: v => page.put("AUTO_SAVER_PCT", v)
            }
        }
    }

    Group {
        title: Lang.tr("Power saver")
        footer: Lang.tr("Turbo is always off in power saver. Lower limits = longer battery life, slower heavy tasks (video export, transcription, virtual machines).")
        SRow {
            label: Lang.tr("Efficiency cores only")
            hint: Lang.tr("Apps run on the low-power cores; the fast cores stay asleep.")
            icon: "\u{F0EE0}"
            iconColor: "#30d158"
            Toggle { checked: page.val("ECORES_ON_SAVER") === 1; onToggled: x => page.put("ECORES_ON_SAVER", x ? 1 : 0) }
        }
        SRow {
            label: Lang.tr("Processor power limit")
            hint: Lang.tr("Sustained power the processor may use.")
            Slide { from: 4; to: 20; stepSize: 1; suffix: " W"; value: page.val("SAV_PL1_W"); onCommitted: v => page.put("SAV_PL1_W", v) }
        }
        SRow {
            label: Lang.tr("Short burst limit")
            hint: Lang.tr("Allowed for a few seconds, keeps apps snappy when they open.")
            Slide { from: 6; to: 30; stepSize: 1; suffix: " W"; value: page.val("SAV_PL2_W"); onCommitted: v => page.put("SAV_PL2_W", v) }
        }
        SRow {
            label: Lang.tr("Graphics clock limit")
            Slide { from: 300; to: 1250; stepSize: 50; suffix: " MHz"; value: page.val("SAV_GPU_MHZ"); onCommitted: v => page.put("SAV_GPU_MHZ", v) }
        }
        SRow {
            label: Lang.tr("Turn off blur and shadows")
            hint: Lang.tr("Applies right away, no password; takes effect the next time power saver turns on.")
            Toggle { checked: page.effects; onToggled: x => { page.effects = x; page.saveDesktop() } }
        }
        SRow {
            label: Lang.tr("Dim the screen by")
            Slide {
                from: 0; to: 50; stepSize: 5
                value: page.dim
                format: v => v === 0 ? Lang.tr("Never") : Math.round(v) + " %"
                onCommitted: v => { page.dim = Math.round(v); page.saveDesktop() }
            }
        }
    }

    Group {
        title: Lang.tr("Balanced on battery")
        footer: Lang.tr("Plugged in, balanced and performance use the full power of the processor.")
        SRow {
            label: Lang.tr("Processor power limit")
            Slide { from: 6; to: 28; stepSize: 1; suffix: " W"; value: page.val("BAL_BAT_PL1_W"); onCommitted: v => page.put("BAL_BAT_PL1_W", v) }
        }
        SRow {
            label: Lang.tr("Short burst limit")
            Slide { from: 8; to: 51; stepSize: 1; suffix: " W"; value: page.val("BAL_BAT_PL2_W"); onCommitted: v => page.put("BAL_BAT_PL2_W", v) }
        }
    }

    Group {
        SRow {
            label: page.dirty || !page.installed ? Lang.tr("Unsaved changes") : Lang.tr("Default values")
            hint: Lang.tr("Asks for your password.")
            Row {
                spacing: 8
                Btn {
                    visible: !page.dirty
                    text: Lang.tr("Restore defaults")
                    onClicked: page.edit = Object.assign({}, page.defaults)
                }
                Btn { visible: page.dirty; text: Lang.tr("Cancel"); onClicked: page.edit = Object.assign({}, page.sys) }
                Btn {
                    visible: page.dirty || !page.installed
                    text: Lang.tr("Apply")
                    icon: "\u{F033E}"
                    kind: "primary"
                    busy: page.applying
                    onClicked: page.apply()
                }
            }
        }
    }
    Note { text: page.msg === "" ? "" : Lang.trf(page.msg, page.msgArg); kind: page.msgKind }
}
