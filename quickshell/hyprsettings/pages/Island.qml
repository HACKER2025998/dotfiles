import QtQuick
import "../components"
import "../services"
import "../island/theme"
import "../i18n"

Page {
    id: page
    title: Lang.tr("Island & Notifications")
    subtitle: Lang.tr("The latto island in the middle of the bar: notifications, music, agent activity, alerts.")

    function g(k) { return LattoConfig.get(k) }
    function s(k, v) { LattoConfig.set(k, v) }
    function secs(ms) { const n = (ms / 1000).toFixed(1).replace(".0", ""); return (Lang.french ? n.replace(".", ",") : n) + " s" }

    Group {
        title: Lang.tr("Notifications")
        SRow {
            label: Lang.tr("Show notifications in the island")
            icon: "\u{F009A}"
            iconColor: "#ff453a"
            Toggle { checked: page.g("notificationsEnabled"); onToggled: v => page.s("notificationsEnabled", v) }
        }
        SRow {
            label: Lang.tr("Display time")
            Slide { from: 2000; to: 15000; stepSize: 500; value: page.g("notificationDuration"); format: v => page.secs(v); onCommitted: v => page.s("notificationDuration", Math.round(v)) }
        }
        SRow {
            label: Lang.tr("Do Not Disturb")
            hint: Lang.tr("Hides notifications (they stay in the list).")
            icon: "\u{F0594}"
            iconColor: "#5e5ce6"
            property bool dnd: false
            id: dndRow
            Component.onCompleted: Sh.run(["latto", "status"], out => dndRow.dnd = /Disturb:\s*true/.test(out))
            Toggle { checked: dndRow.dnd; onToggled: v => { dndRow.dnd = v; Sh.detached(["latto", "dnd", v ? "on" : "off"]) } }
        }
        SRow {
            label: Lang.tr("Let urgent alerts through in Do Not Disturb")
            Toggle { checked: page.g("dndAllowCritical"); onToggled: v => page.s("dndAllowCritical", v) }
        }
        SRow {
            label: Lang.tr("Stay quiet when the app is already in front")
            Toggle { checked: page.g("quietWhenFocused"); onToggled: v => page.s("quietWhenFocused", v) }
        }
    }

    Group {
        title: Lang.tr("Island")
        SRow {
            label: Lang.tr("Open on hover")
            Toggle { checked: page.g("hoverToExpand"); onToggled: v => page.s("hoverToExpand", v) }
        }
        SRow {
            label: Lang.tr("Hide in full screen")
            Toggle { checked: page.g("hideInFullscreen"); onToggled: v => page.s("hideInFullscreen", v) }
        }
        SRow {
            label: Lang.tr("Always show what's playing")
            Toggle { checked: page.g("mediaAlwaysShown"); onToggled: v => page.s("mediaAlwaysShown", v) }
        }
        SRow {
            label: Lang.tr("Song lyrics")
            Toggle { checked: page.g("showLyrics"); onToggled: v => page.s("showLyrics", v) }
        }
        SRow {
            label: Lang.tr("Clipboard history")
            Toggle { checked: page.g("clipboardEnabled"); onToggled: v => page.s("clipboardEnabled", v) }
        }
        SRow {
            label: Lang.tr("Camera and microphone indicators")
            hint: Lang.tr("A colored dot when an app uses the camera or the microphone.")
            Toggle { checked: page.g("privacyIndicators"); onToggled: v => page.s("privacyIndicators", v) }
        }
        SRow {
            label: Lang.tr("Caps Lock indicator")
            Toggle { checked: page.g("capsLockIndicator"); onToggled: v => page.s("capsLockIndicator", v) }
        }
        SRow {
            label: Lang.tr("Alert when a Bluetooth device connects")
            Toggle { checked: page.g("bluetoothAlerts"); onToggled: v => page.s("bluetoothAlerts", v) }
        }
        SRow {
            label: Lang.tr("Indicator duration (volume, brightness)")
            Slide { from: 500; to: 4000; stepSize: 100; value: page.g("hudDuration"); format: v => page.secs(v); onCommitted: v => page.s("hudDuration", Math.round(v)) }
        }
    }

    Group {
        title: Lang.tr("Agents (Claude Code, Codex, Gemini)")
        SRow {
            label: Lang.tr("Claude Code activity in the island")
            Toggle { checked: page.g("claudeActivity"); onToggled: v => page.s("claudeActivity", v) }
        }
        SRow {
            label: Lang.tr("Other agents' activity")
            Toggle { checked: page.g("agentActivity"); onToggled: v => page.s("agentActivity", v) }
        }
    }

    Group {
        title: Lang.tr("Pomodoro timer")
        SRow {
            label: Lang.tr("Focus")
            Slide { from: 5; to: 90; stepSize: 5; suffix: " min"; value: page.g("pomodoroFocusMinutes"); onCommitted: v => page.s("pomodoroFocusMinutes", Math.round(v)) }
        }
        SRow {
            label: Lang.tr("Break")
            Slide { from: 1; to: 30; suffix: " min"; value: page.g("pomodoroBreakMinutes"); onCommitted: v => page.s("pomodoroBreakMinutes", Math.round(v)) }
        }
        SRow {
            label: Lang.tr("Do Not Disturb while focusing")
            Toggle { checked: page.g("pomodoroDnd"); onToggled: v => page.s("pomodoroDnd", v) }
        }
        SRow {
            label: Lang.tr("Sound when a timer ends")
            Toggle { checked: page.g("timerSound"); onToggled: v => page.s("timerSound", v) }
        }
    }
}
