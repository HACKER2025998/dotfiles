pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../i18n"

// Idle, sleep and hibernation.
//  - Idle (user): ~/.config/hypr/hypridle.conf, rewritten whole, hypridle restarted.
//  - System (root, one pkexec prompt): /etc/systemd/sleep.conf.d/50-hibernate.conf,
//    /etc/systemd/logind.conf.d/50-hibernate.conf, /etc/UPower/UPower.conf.d/50-hibernate.conf.
//  - Battery charge mode: /sys/class/power_supply/BAT0/charge_types (pkexec).
Singleton {
    id: power

    readonly property string home: Quickshell.env("HOME")
    readonly property string idlePath: home + "/.config/hypr/hypridle.conf"
    readonly property string sleepPath: "/etc/systemd/sleep.conf.d/50-hibernate.conf"
    readonly property string logindPath: "/etc/systemd/logind.conf.d/50-hibernate.conf"
    readonly property string upowerPath: "/etc/UPower/UPower.conf.d/50-hibernate.conf"
    readonly property string batteryDir: "/sys/class/power_supply/BAT0"

    // ---- idle (seconds, 0 = never)
    property bool idleLoaded: false
    property int lockTimeout: 600
    property int dpmsTimeout: 0
    property int sleepTimeout: 900
    property string sleepAction: "suspend-then-hibernate"
    property bool warnBefore: true
    property string generalBlock: ""

    // ---- system
    property bool sysLoaded: false
    property int hibernateDelayMin: 60
    property bool hibernateOnAC: false
    property string lid: "suspend-then-hibernate"
    property string lidAC: "suspend-then-hibernate"
    property string powerKey: "ignore"
    property string powerKeyLong: "poweroff"
    property string suspendKey: "suspend-then-hibernate"
    property int pctLow: 20
    property int pctCritical: 10
    property int pctAction: 5
    property string criticalAction: "Hibernate"
    property bool applying: false
    property string lastError: ""

    // ---- battery
    property string chargeTypes: ""
    readonly property var chargeModes: (chargeTypes.match(/[\w]+/g) || [])
    readonly property string chargeMode: { const m = chargeTypes.match(/\[(\w+)\]/); return m ? m[1] : "" }

    function parseIni(text) {
        const out = {}
        for (const raw of (text || "").split("\n")) {
            const line = raw.trim()
            if (line === "" || line.startsWith("#") || line.startsWith(";") || line.startsWith("[")) continue
            const i = line.indexOf("=")
            if (i > 0) out[line.slice(0, i).trim()] = line.slice(i + 1).trim()
        }
        return out
    }
    function toMinutes(s) {
        if (!s) return 60
        const m = String(s).match(/^(\d+)\s*(h|min|m|s)?$/)
        if (!m) return 60
        const n = parseInt(m[1])
        return m[2] === "h" ? n * 60 : m[2] === "s" ? Math.round(n / 60) : n
    }

    // ---------- idle ----------
    function parseIdle(text) {
        const g = text.match(/general\s*\{[\s\S]*?\n\}/)
        generalBlock = g ? g[0] : ""
        let lock = 0, dpms = 0, sleep = 0, warn = false, action = sleepAction
        const blocks = text.match(/listener\s*\{[\s\S]*?\n\}/g) || []
        for (const b of blocks) {
            if (/^\s*#/m.test(b) && !/^\s*timeout/m.test(b)) continue
            const t = b.match(/^\s*timeout\s*=\s*(\d+)/m)
            const cmd = (b.match(/^\s*on-timeout\s*=\s*(.*)$/m) || [, ""])[1]
            if (!t) continue
            const secs = parseInt(t[1])
            if (/notify-send/.test(cmd)) warn = true
            else if (/lock-session|hyprlock|LockScreen/.test(cmd)) lock = secs
            else if (/dpms/.test(cmd)) dpms = secs
            else if (/systemctl\s+(suspend-then-hibernate|suspend|hibernate|hybrid-sleep|poweroff)/.test(cmd)) {
                sleep = secs
                action = cmd.match(/systemctl\s+(suspend-then-hibernate|suspend|hibernate|hybrid-sleep|poweroff)/)[1]
            }
        }
        lockTimeout = lock; dpmsTimeout = dpms; sleepTimeout = sleep; warnBefore = warn; sleepAction = action
        idleLoaded = true
    }

    function idleText() {
        const general = generalBlock !== "" ? generalBlock : "general {\n"
            + "    inhibit_sleep = 3\n"
            + "    lock_cmd = $HOME/.config/hypr/scripts/LockScreen.sh\n"
            + "    before_sleep_cmd = loginctl lock-session\n"
            + "    after_sleep_cmd = hyprctl dispatch 'hl.dsp.dpms({ action = \"enable\" })'\n"
            + "    ignore_dbus_inhibit = false\n}"
        let s = general + "\n\n# Timers below are written by Settings (HyprSettingsLatto). Change them from the app.\n"
        if (warnBefore && lockTimeout > 60)
            s += "\n# Warn one minute before the lock\nlistener {\n    timeout = " + (lockTimeout - 60)
                + "\n    on-timeout = notify-send -a \"" + Lang.tr("Settings") + "\" \"" + Lang.tr("Idle") + "\" \"" + Lang.tr("The screen locks in one minute") + "\"\n}\n"
        if (lockTimeout > 0)
            s += "\n# Lock\nlistener {\n    timeout = " + lockTimeout + "\n    on-timeout = loginctl lock-session\n}\n"
        if (dpmsTimeout > 0)
            s += "\n# Screen off\nlistener {\n    timeout = " + dpmsTimeout
                + "\n    on-timeout = hyprctl dispatch 'hl.dsp.dpms({ action = \"disable\" })'"
                + "\n    on-resume = hyprctl dispatch 'hl.dsp.dpms({ action = \"enable\" })'\n}\n"
        if (sleepTimeout > 0)
            s += "\n# Sleep (" + sleepAction + "). With suspend-then-hibernate the machine hibernates after\n"
                + "# HibernateDelaySec asleep (/etc/systemd/sleep.conf.d/50-hibernate.conf).\nlistener {\n    timeout = "
                + sleepTimeout + "\n    on-timeout = systemctl " + sleepAction + "\n}\n"
        return s
    }

    function setIdle(changes) {
        for (const k of Object.keys(changes)) power[k] = changes[k]
        idleFile.setText(idleText())
        restartIdle.restart()
    }
    Timer {
        id: restartIdle
        interval: 400
        onTriggered: Quickshell.execDetached(["sh", "-c", "pkill -x hypridle; sleep 0.3; setsid -f hypridle >/dev/null 2>&1"])
    }

    // ---------- system ----------
    function sleepText() {
        return "# Written by Settings (HyprSettingsLatto).\n[Sleep]\nHibernateDelaySec=" + hibernateDelayMin + "min\n"
            + "HibernateOnACPower=" + (hibernateOnAC ? "yes" : "no") + "\n"
    }
    function logindText() {
        return "# Written by Settings (HyprSettingsLatto). HandlePowerKey=ignore leaves the power\n"
            + "# button to Hyprland, which opens the power menu.\n[Login]\n"
            + "HandleLidSwitch=" + lid + "\nHandleLidSwitchExternalPower=" + lidAC + "\n"
            + "HandleSuspendKey=" + suspendKey + "\nHandlePowerKey=" + powerKey + "\n"
            + "HandlePowerKeyLongPress=" + powerKeyLong + "\n"
    }
    function upowerText() {
        return "# Written by Settings (HyprSettingsLatto). UPower needs Low > Critical > Action.\n[UPower]\n"
            + "PercentageLow=" + pctLow + ".0\nPercentageCritical=" + pctCritical + ".0\n"
            + "PercentageAction=" + pctAction + ".0\nCriticalPowerAction=" + criticalAction + "\n"
    }

    // One password prompt for the three files. Callback gets (ok, message).
    function applySystem(cb) {
        if (applying) return
        if (!(pctLow > pctCritical && pctCritical > pctAction)) {
            lastError = "Levels must be: low > critical > action."
            if (cb) cb(false, lastError)
            return
        }
        applying = true
        lastError = ""
        const script = 'set -e; umask 022; mkdir -p /etc/systemd/sleep.conf.d /etc/systemd/logind.conf.d /etc/UPower/UPower.conf.d; '
            + 'printf %s "$1" > ' + sleepPath + '; printf %s "$2" > ' + logindPath + '; printf %s "$3" > ' + upowerPath + '; '
            + 'systemctl kill -s HUP systemd-logind; systemctl try-restart upower.service'
        Sh.run(["pkexec", "sh", "-c", script, "sh", sleepText(), logindText(), upowerText()], (out, code, err) => {
            applying = false
            if (code !== 0) lastError = code === 126 || code === 127 ? "Cancelled (wrong password or window closed)." : (err.trim() || "Error " + code)
            reloadSystem()
            if (cb) cb(code === 0, lastError)
        })
    }

    function setChargeMode(mode, cb) {
        Sh.run(["pkexec", "sh", "-c", 'printf %s "$1" > ' + batteryDir + '/charge_types', "sh", mode], (out, code, err) => {
            chargeFile.reload()
            if (cb) cb(code === 0, code === 0 ? "" : (err.trim() || "Cancelled"))
        })
    }

    function reloadSystem() { sleepFile.reload(); logindFile.reload(); upowerFile.reload() }
    function reloadAll() { idleFile.reload(); reloadSystem(); chargeFile.reload() }

    FileView {
        id: idleFile
        path: power.idlePath
        printErrors: false
        onLoaded: power.parseIdle(text())
    }
    FileView {
        id: sleepFile
        path: power.sleepPath
        printErrors: false
        onLoaded: {
            const o = power.parseIni(text())
            power.hibernateDelayMin = power.toMinutes(o.HibernateDelaySec || "60min")
            power.hibernateOnAC = (o.HibernateOnACPower || "yes") === "yes"
            power.sysLoaded = true
        }
    }
    FileView {
        id: logindFile
        path: power.logindPath
        printErrors: false
        onLoaded: {
            const o = power.parseIni(text())
            power.lid = o.HandleLidSwitch || "suspend"
            power.lidAC = o.HandleLidSwitchExternalPower || power.lid
            power.powerKey = o.HandlePowerKey || "poweroff"
            power.powerKeyLong = o.HandlePowerKeyLongPress || "poweroff"
            power.suspendKey = o.HandleSuspendKey || "suspend"
        }
    }
    FileView {
        id: upowerFile
        path: power.upowerPath
        printErrors: false
        onLoaded: {
            const o = power.parseIni(text())
            power.pctLow = Math.round(parseFloat(o.PercentageLow || "20"))
            power.pctCritical = Math.round(parseFloat(o.PercentageCritical || "5"))
            power.pctAction = Math.round(parseFloat(o.PercentageAction || "2"))
            power.criticalAction = o.CriticalPowerAction || "HybridSleep"
        }
    }
    FileView {
        id: chargeFile
        path: power.batteryDir + "/charge_types"
        printErrors: false
        blockLoading: false
        onLoaded: power.chargeTypes = text().trim()
    }
}
