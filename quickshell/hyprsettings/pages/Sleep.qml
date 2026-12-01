import QtQuick
import "../components"
import "../services"
import "../island/theme"
import "../i18n"

Page {
    id: page
    title: Lang.tr("Sleep & Hibernation")
    subtitle: Lang.tr("What happens when you leave the computer alone, close the lid or press the power button.")

    property bool dirty: false
    property string msg: ""
    property string msgKind: "info"

    // Seconds -> "10 minutes", "1 hour", "Never", in the UI language.
    function dur(s) {
        if (s === 0) return Lang.tr("Never")
        const m = s / 60
        if (m < 60) return m === 1 ? Lang.tr("1 minute") : Lang.trf("%1 minutes", m)
        const h = m / 60
        return h === 1 ? Lang.tr("1 hour") : Lang.trf("%1 hours", Lang.french ? String(h).replace(".", ",") : h)
    }
    readonly property var minutes: [60, 120, 180, 300, 600, 900, 1200, 1800, 2700, 3600, 7200, 0].map(v => ({ label: page.dur(v), value: v }))
    readonly property var lidActions: [
        { label: Lang.tr("Sleep, then hibernate"), value: "suspend-then-hibernate" }, { label: Lang.tr("Sleep"), value: "suspend" },
        { label: Lang.tr("Hibernate"), value: "hibernate" }, { label: Lang.tr("Lock only"), value: "lock" },
        { label: Lang.tr("Do nothing"), value: "ignore" }
    ]
    function withCurrent(list, v) {
        return list.some(o => o.value === v) ? list : list.concat([{ label: page.dur(v), value: v }])
    }
    function setDirty() { page.dirty = true; page.msg = "" }

    Component.onCompleted: Power.reloadAll()

    Group {
        title: Lang.tr("When idle")
        footer: Lang.tr("Applied right away (hypridle restarts). Sleep never starts during a full-screen video.")
        SRow {
            label: Lang.tr("Lock the screen after")
            icon: "\u{F033E}"
            iconColor: "#5e5ce6"
            Combo { options: page.withCurrent(page.minutes, Power.lockTimeout); current: Power.lockTimeout; onPicked: v => Power.setIdle({ lockTimeout: v }) }
        }
        SRow {
            label: Lang.tr("Warn one minute before")
            hint: Lang.tr("Notification “the screen locks in one minute”.")
            Toggle { checked: Power.warnBefore; onToggled: v => Power.setIdle({ warnBefore: v }) }
        }
        SRow {
            label: Lang.tr("Turn the screen off after")
            Combo { options: page.withCurrent(page.minutes, Power.dpmsTimeout); current: Power.dpmsTimeout; onPicked: v => Power.setIdle({ dpmsTimeout: v }) }
        }
        SRow {
            label: Lang.tr("Sleep after")
            icon: "\u{F0904}"
            iconColor: "#5e5ce6"
            Combo { options: page.withCurrent(page.minutes, Power.sleepTimeout); current: Power.sleepTimeout; onPicked: v => Power.setIdle({ sleepTimeout: v }) }
        }
        SRow {
            label: Lang.tr("Sleep type")
            hint: Power.sleepAction === "suspend-then-hibernate" ? Lang.tr("Quick sleep, then hibernation after the delay below (on battery).")
                : Power.sleepAction === "hibernate" ? Lang.tr("Session saved to disk, computer powered off. Slower to wake up.")
                : Lang.tr("Plain sleep: wakes up instantly, uses a little battery.")
            enabled: Power.sleepTimeout > 0
            Segmented {
                options: [{ label: Lang.tr("Sleep"), value: "suspend" }, { label: Lang.tr("Sleep + hibernate"), value: "suspend-then-hibernate" },
                          { label: Lang.tr("Hibernate"), value: "hibernate" }]
                current: Power.sleepAction
                onPicked: v => Power.setIdle({ sleepAction: v })
            }
        }
    }

    Group {
        title: Lang.tr("Hibernation")
        footer: Lang.tr("Hibernation saves your session (open windows) to disk and powers the computer off: it uses no power at all.")
        SRow {
            label: Lang.tr("Hibernate after")
            hint: Lang.tr("Time spent asleep before hibernating.")
            icon: "\u{F0717}"
            iconColor: "#5e5ce6"
            Combo {
                options: [15, 30, 45, 60, 90, 120, 180, 360, 720].map(m => ({ label: page.dur(m * 60), value: m }))
                current: Power.hibernateDelayMin
                onPicked: v => { Power.hibernateDelayMin = v; page.setDirty() }
            }
        }
        SRow {
            label: Lang.tr("Also hibernate when plugged in")
            hint: Lang.tr("Off: when plugged in, the computer stays asleep.")
            Toggle { checked: Power.hibernateOnAC; onToggled: v => { Power.hibernateOnAC = v; page.setDirty() } }
        }
    }

    Group {
        title: Lang.tr("Lid and buttons")
        SRow {
            label: Lang.tr("Lid closed, on battery")
            icon: "\u{F0322}"
            iconColor: "#8e8e93"
            Combo { width: 240; options: page.lidActions; current: Power.lid; onPicked: v => { Power.lid = v; page.setDirty() } }
        }
        SRow {
            label: Lang.tr("Lid closed, plugged in")
            Combo { width: 240; options: page.lidActions; current: Power.lidAC; onPicked: v => { Power.lidAC = v; page.setDirty() } }
        }
        SRow {
            label: Lang.tr("Power button (short press)")
            icon: "\u{F0425}"
            iconColor: "#8e8e93"
            Combo {
                width: 240
                options: [{ label: Lang.tr("Open the power menu"), value: "ignore" }, { label: Lang.tr("Sleep"), value: "suspend" },
                          { label: Lang.tr("Hibernate"), value: "hibernate" }, { label: Lang.tr("Power off"), value: "poweroff" }]
                current: Power.powerKey
                onPicked: v => { Power.powerKey = v; page.setDirty() }
            }
        }
        SRow {
            label: Lang.tr("Power button (long press)")
            Combo {
                width: 240
                options: [{ label: Lang.tr("Power off"), value: "poweroff" }, { label: Lang.tr("Hibernate"), value: "hibernate" }, { label: Lang.tr("Do nothing"), value: "ignore" }]
                current: Power.powerKeyLong
                onPicked: v => { Power.powerKeyLong = v; page.setDirty() }
            }
        }
        SRow {
            visible: page.dirty
            label: Lang.tr("Unsaved changes")
            hint: Lang.tr("These are system settings: your password is required.")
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
                        page.msg = ok ? "Saved. The new settings apply right away." : err
                        page.msgKind = ok ? "ok" : "error"
                    })
                }
            }
        }
    }
    Note { text: Lang.tr(page.msg); kind: page.msgKind }

    Group {
        title: Lang.tr("Now")
        SRow {
            label: Lang.tr("Lock, sleep or hibernate")
            Row {
                spacing: 8
                Btn { text: Lang.tr("Lock"); icon: "\u{F033E}"; onClicked: Sh.detached(["loginctl", "lock-session"]) }
                Btn { text: Lang.tr("Sleep"); icon: "\u{F0904}"; onClicked: Sh.detached(["systemctl", "suspend"]) }
                Btn { text: Lang.tr("Hibernate"); icon: "\u{F0717}"; onClicked: Sh.detached(["systemctl", "hibernate"]) }
            }
        }
    }
}
