pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// ~/.config/latto/config.json, the island's settings (latto-island/services/Settings.qml
// lists every key and its default). Only the keys changed here are written; latto
// picks them up live.
Singleton {
    id: cfg

    readonly property var defaults: ({
        fontFamily: "", accentColor: "#0a84ff", hoverToExpand: true, hideInFullscreen: true,
        mediaAlwaysShown: false, nowPlayingDuration: 4000, claudeActivity: true, agentActivity: true,
        claudeInputDuration: 10000, pomodoroFocusMinutes: 25, pomodoroBreakMinutes: 5,
        pomodoroLongBreakMinutes: 15, pomodoroRounds: 4, pomodoroDnd: true, nightLightTemperature: 4500,
        notificationsEnabled: true, notificationDuration: 5000, dndAllowCritical: true, quietWhenFocused: true,
        lowBatteryPercent: 15, hudDuration: 1500, statsInterval: 2000, showLyrics: true, clipboardEnabled: true,
        calendarEnabled: false, privacyIndicators: true, capsLockIndicator: true, bluetoothAlerts: true,
        timerSound: true
    })
    property var data: ({})

    function get(key) { return key in data ? data[key] : defaults[key] }
    function set(key, value) {
        const o = Object.assign({}, data)
        o[key] = value
        data = o
        file.setText(JSON.stringify(o, null, 2) + "\n")
    }

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.config/latto/config.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { cfg.data = JSON.parse(text()) || {} } catch (e) {} }
    }
}
