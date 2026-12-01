import QtQuick
import Quickshell
import "../components"
import "../services"
import "../island/theme"
import "../i18n"

Page {
    id: page
    title: Lang.tr("Date & Time")
    subtitle: Lang.tr("Time zone, automatic time and the bar clock format.")

    property string tz: ""
    property bool ntp: true
    property bool synced: false
    property var zones: []
    property string filter: ""
    property string msg: ""

    SystemClock { id: clock; precision: SystemClock.Seconds }

    function load() {
        Sh.run(["timedatectl", "show"], out => {
            const o = {}
            for (const l of out.split("\n")) { const i = l.indexOf("="); if (i > 0) o[l.slice(0, i)] = l.slice(i + 1) }
            page.tz = o.Timezone || ""; page.ntp = o.NTP === "yes"; page.synced = o.NTPSynchronized === "yes"
        })
        if (zones.length === 0) Sh.run(["timedatectl", "list-timezones"], out => page.zones = out.split("\n").filter(z => z))
    }
    // timedatectl asks for the password itself (polkit) when needed.
    function setTz(z) {
        Sh.run(["timedatectl", "set-timezone", z], (o, code, err) => { page.msg = code === 0 ? "" : (err.trim() || "Cancelled"); page.load() })
    }
    function setNtp(on) {
        Sh.run(["timedatectl", "set-ntp", on ? "true" : "false"], (o, code, err) => { page.msg = code === 0 ? "" : (err.trim() || "Cancelled"); page.load() })
    }
    Component.onCompleted: load()

    Group {
        SRow {
            label: Qt.formatDateTime(clock.date, "dddd d MMMM yyyy")
            hint: Lang.trf("Time zone: %1", page.tz) + (page.synced ? " · " + Lang.tr("time synced from the Internet") : "")
            icon: "\u{F0150}"
            iconColor: "#ff453a"
            Text {
                text: Qt.formatDateTime(clock.date, "HH:mm:ss")
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: 22
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
        SRow {
            label: Lang.tr("Set time automatically")
            hint: Lang.tr("Using time servers on the Internet (NTP).")
            Toggle { checked: page.ntp; onToggled: v => page.setNtp(v) }
        }
        SRow {
            label: Lang.tr("Bar clock format")
            Combo {
                width: 220
                options: [{ label: "14:05", value: "HH:mm" }, { label: "14:05:09", value: "HH:mm:ss" }, { label: "2:05 PM", value: "h:mm AP" },
                          { label: Qt.formatDateTime(new Date(2026, 11, 1, 14, 5), "ddd HH:mm"), value: "ddd HH:mm" }, { label: Qt.formatDateTime(new Date(2026, 11, 1, 14, 5), "ddd d MMM HH:mm"), value: "ddd d MMM HH:mm" }]
                current: BarLayout.clockFormat
                onPicked: v => BarLayout.setClock(v)
            }
        }
    }
    Note { text: Lang.tr(page.msg); kind: "error" }

    Group {
        title: Lang.tr("Time zone")
        footer: Lang.tr("Your password may be asked.")
        SRow {
            label: Lang.tr("Search for a city")
            Field { width: 260; icon: "\u{F0349}"; placeholder: Lang.tr("Paris, Abidjan, Montreal…"); onTextChanged: page.filter = text }
        }
        Repeater {
            model: page.filter.length < 2 ? [] : page.zones.filter(z => z.toLowerCase().replace(/_/g, " ").includes(page.filter.toLowerCase())).slice(0, 12)
            delegate: SRow {
                required property string modelData
                label: modelData.split("/").pop().replace(/_/g, " ")
                hint: modelData
                clickable: true
                onClicked: page.setTz(modelData)
                Value { text: modelData === page.tz ? "✓ " + Lang.tr("current") : Lang.tr("Choose") }
            }
        }
    }
}
