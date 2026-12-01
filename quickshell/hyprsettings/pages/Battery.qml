import QtQuick
import Quickshell.Services.UPower
import "../components"
import "../services"
import "../island/theme"
import "../i18n"

Page {
    id: page
    title: Lang.tr("Battery")
    subtitle: Lang.tr("Battery status and health, power mode, charge protection and low battery alerts.")

    readonly property var dev: UPower.displayDevice
    readonly property real pct: dev ? dev.percentage * 100 : 0
    readonly property bool charging: dev ? dev.state === UPowerDeviceState.Charging : false
    readonly property bool full: dev ? dev.state === UPowerDeviceState.FullyCharged : false
    property var bat: ({})
    property string msg: ""            // English source, shown with Lang.trf(msg, msgArg)
    property string msgArg: ""
    property string msgKind: "info"
    property bool dirty: false

    function hm(secs) {
        if (!secs || secs <= 0) return ""
        const h = Math.floor(secs / 3600), m = Math.round((secs % 3600) / 60)
        return h > 0 ? h + " h " + (m < 10 ? "0" : "") + m : m + " min"
    }
    function readSys() {
        Sh.script('d=/sys/class/power_supply/BAT0; for f in energy_full energy_full_design cycle_count manufacturer model_name technology power_now; do printf "%s=%s\\n" $f "$(cat $d/$f 2>/dev/null)"; done', [], out => {
            const o = {}
            for (const l of out.split("\n")) { const i = l.indexOf("="); if (i > 0) o[l.slice(0, i)] = l.slice(i + 1) }
            page.bat = o
        })
    }
    readonly property real health: bat.energy_full && bat.energy_full_design ? Math.min(100, 100 * parseFloat(bat.energy_full) / parseFloat(bat.energy_full_design)) : -1
    function modeLabel(m) {
        const n = ({ Fast: "Fast charge", Standard: "Standard", Long_Life: "Protect battery", Adaptive: "Adaptive", Custom: "Custom" })[m]
        return n ? Lang.tr(n) : m
    }
    function setDirty() { page.dirty = true }

    Component.onCompleted: { readSys(); Power.reloadAll() }
    Timer { interval: 10000; running: true; repeat: true; onTriggered: page.readSys() }

    Group {
        SRow {
            label: Math.round(page.pct) + " %" + " · " + (page.charging ? Lang.tr("charging") : page.full ? Lang.tr("charged") : UPower.onBattery ? Lang.tr("on battery") : Lang.tr("plugged in"))
            hint: page.charging && page.dev.timeToFull > 0 ? Lang.trf("Full in %1", page.hm(page.dev.timeToFull))
                : UPower.onBattery && page.dev && page.dev.timeToEmpty > 0 ? Lang.trf("About %1 left", page.hm(page.dev.timeToEmpty))
                : ""
            icon: page.charging ? "\u{F0084}" : "\u{F0079}"
            iconColor: page.pct <= 20 && !page.charging ? Theme.red : Theme.green
            Rectangle {
                width: 220; height: 12; radius: 6
                color: Theme.surfaceRaised
                Rectangle {
                    width: parent.width * page.pct / 100
                    height: parent.height; radius: 6
                    color: page.pct <= 20 && !page.charging ? Theme.red : Theme.green
                }
            }
        }
        SRow {
            label: Lang.tr("Battery health")
            hint: page.health >= 0 ? Lang.tr("Current capacity compared with when it was new.") + (page.bat.cycle_count ? " " + Lang.trf("%1 charge cycles.", page.bat.cycle_count) : "") : ""
            Value { text: page.health >= 0 ? Math.round(page.health) + " %" : "—" }
        }
        SRow {
            label: Lang.tr("Current power draw")
            Value { text: page.dev && page.dev.changeRate > 0 ? page.dev.changeRate.toFixed(1) + " W" : "—" }
        }
        SRow {
            label: Lang.tr("Model")
            Value { text: [page.bat.manufacturer, page.bat.model_name, page.bat.technology].filter(x => x).join(" · ") }
        }
    }

    Group {
        title: Lang.tr("Power mode")
        footer: Lang.tr("Power saver: the battery lasts longer. Performance: faster, but warmer and uses more power.")
        SRow {
            label: Lang.tr("Profile")
            icon: "\u{F140B}"
            iconColor: "#30d158"
            Segmented {
                options: [{ label: Lang.tr("Power saver"), value: PowerProfile.PowerSaver }, { label: Lang.tr("Balanced"), value: PowerProfile.Balanced }]
                    .concat(PowerProfiles.hasPerformanceProfile ? [{ label: Lang.tr("Performance"), value: PowerProfile.Performance }] : [])
                current: PowerProfiles.profile
                onPicked: v => PowerProfiles.profile = v
            }
        }
    }

    Group {
        visible: Power.chargeModes.length > 0
        title: Lang.tr("Charging")
        footer: Lang.tr("“Protect battery” stops charging before 100 % (around 60–80 % depending on the Lenovo model): best if the laptop stays plugged in. Asks for your password.")
        SRow {
            label: Lang.tr("Charge mode")
            icon: "\u{F0084}"
            iconColor: "#30d158"
            Segmented {
                options: Power.chargeModes.map(m => ({ label: page.modeLabel(m), value: m }))
                current: Power.chargeMode
                onPicked: v => Power.setChargeMode(v, (ok, err) => {
                    page.msg = ok ? "Charge mode: %1." : "Not changed: %1"
                    page.msgArg = ok ? ({ Fast: "Fast charge", Standard: "Standard", Long_Life: "Protect battery" })[v] || v : err
                    page.msgKind = ok ? "ok" : "error"
                })
            }
        }
    }

    Group {
        title: Lang.tr("Low battery")
        footer: Lang.tr("When the battery reaches the “action” level, the computer saves your session and powers off (hibernation): nothing is lost. Levels must be: low > critical > action.")
        SRow {
            label: Lang.tr("Alert in the latto island")
            hint: Lang.tr("A small notification when the battery drops below this level.")
            Slide {
                from: 5; to: 50; stepSize: 1; suffix: " %"
                value: LattoConfig.get("lowBatteryPercent")
                onCommitted: v => LattoConfig.set("lowBatteryPercent", Math.round(v))
            }
        }
        SRow {
            label: Lang.tr("“Low” level (system)")
            Slide { from: 10; to: 50; stepSize: 1; suffix: " %"; value: Power.pctLow; onCommitted: v => { Power.pctLow = Math.round(v); page.setDirty() } }
        }
        SRow {
            label: Lang.tr("“Critical” level")
            Slide { from: 3; to: 30; stepSize: 1; suffix: " %"; value: Power.pctCritical; onCommitted: v => { Power.pctCritical = Math.round(v); page.setDirty() } }
        }
        SRow {
            label: Lang.tr("“Action” level")
            Slide { from: 2; to: 20; stepSize: 1; suffix: " %"; value: Power.pctAction; onCommitted: v => { Power.pctAction = Math.round(v); page.setDirty() } }
        }
        SRow {
            label: Lang.tr("Action at this level")
            Combo {
                options: [{ label: Lang.tr("Hibernate (recommended)"), value: "Hibernate" }, { label: Lang.tr("Power off"), value: "PowerOff" },
                          { label: Lang.tr("Hybrid sleep"), value: "HybridSleep" }, { label: Lang.tr("Do nothing"), value: "Ignore" }]
                current: Power.criticalAction
                onPicked: v => { Power.criticalAction = v; page.setDirty() }
            }
        }
        SRow {
            visible: page.dirty
            label: Lang.tr("Unsaved changes")
            Row {
                spacing: 8
                Btn { text: Lang.tr("Cancel"); onClicked: { Power.reloadSystem(); page.dirty = false } }
                Btn {
                    text: Lang.tr("Apply")
                    icon: "\u{F033E}"
                    kind: "primary"
                    busy: Power.applying
                    onClicked: Power.applySystem((ok, err) => {
                        page.dirty = !ok
                        page.msg = ok ? "Saved." : err
                        page.msgArg = ""
                        page.msgKind = ok ? "ok" : "error"
                    })
                }
            }
        }
    }
    Note { text: page.msg === "" ? "" : Lang.trf(page.msg, Lang.tr(page.msgArg)); kind: page.msgKind }
}
