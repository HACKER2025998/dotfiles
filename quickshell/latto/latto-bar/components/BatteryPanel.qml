import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../../latto-island/services"
import "../../latto-island/theme"
import "../../i18n"

// Battery popover (click the battery on the latto bar): charge, time left,
// and the power mode. The mode goes through the power-profiles D-Bus API
// (tlp-pd on this machine, power-profiles-daemon elsewhere), no password.
Column {
    id: root
    signal done()
    spacing: 12

    readonly property int pct: Math.max(0, Math.min(100, Battery.percent))
    readonly property bool plugged: Battery.status === "Charging" || Battery.status === "Full"
        || Battery.status === "Not charging"
    readonly property color levelColor: plugged ? Theme.green : pct <= 20 ? Theme.red : Theme.text
    property string timeLeft: ""
    property real watts: 0

    readonly property var modes: [
        { id: PowerProfile.PowerSaver, icon: "leaf", name: Lang.tr("Power saver"),
          hint: Lang.tr("Longer battery life, slower and cooler"), color: Theme.green },
        { id: PowerProfile.Balanced, icon: "balance", name: Lang.tr("Balanced"),
          hint: Lang.tr("Good speed with sensible power use"), color: Theme.blue },
        { id: PowerProfile.Performance, icon: "gauge", name: Lang.tr("Performance"),
          hint: Lang.tr("Full speed, uses more battery and runs warmer"), color: Theme.orange }
    ]
    readonly property var current: modes.find(m => m.id === PowerProfiles.profile) || modes[1]

    // Time left / to full and the current draw, from UPower.
    Process {
        id: upower
        running: true
        command: ["sh", "-c", "upower -i $(upower -e | grep -m1 BAT) 2>/dev/null | grep -E 'time to (empty|full)|energy-rate'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = this.text;
                const m = t.match(/time to (empty|full):\s*([\d.,]+)\s*(\w+)/);
                if (m) {
                    const n = parseFloat(m[2].replace(",", "."));
                    let span = m[3].startsWith("hour") ? Math.floor(n) + " h " + String(Math.round((n % 1) * 60)).padStart(2, "0")
                        : Math.round(n) + " min";
                    root.timeLeft = m[1] === "empty" ? Lang.trf("%1 left", span) : Lang.trf("Full in %1", span);
                } else root.timeLeft = "";
                const w = t.match(/energy-rate:\s*([\d.,]+)/);
                root.watts = w ? parseFloat(w[1].replace(",", ".")) : 0;
            }
        }
    }
    Timer { interval: 15000; running: true; repeat: true; onTriggered: upower.running = true }
    Connections {
        target: Battery
        function onStatusChanged() { upower.running = true }
    }

    // Header: icon, title, big percentage.
    Item {
        width: parent.width
        height: 44
        Column {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Row {
                spacing: 8
                BarIcon {
                    name: root.plugged ? "bolt" : "battery"
                    color: root.plugged ? Theme.green : Theme.text
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: Lang.tr("Battery")
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
            Text {
                text: [Lang.tr(({ "Charging": "Charging", "Discharging": "On battery", "Full": "Charged",
                                  "Not charging": "Plugged in (charging paused)" })[Battery.status] || Battery.status),
                       root.timeLeft,
                       root.watts > 0.1 ? root.watts.toFixed(1) + " W" : ""].filter(x => x).join(" · ")
                color: Theme.textSecondary
                font.family: Theme.fontFamily
                font.pixelSize: 11
            }
        }
        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.pct + "%"
            color: root.levelColor
            font.family: Theme.fontFamily
            font.pixelSize: 26
            font.weight: Font.Bold
            font.features: { "tnum": 1 }
        }
    }

    // Charge bar.
    Rectangle {
        width: parent.width
        height: 6
        radius: 3
        color: Theme.surfaceRaised
        Rectangle {
            width: parent.width * root.pct / 100
            height: parent.height
            radius: parent.radius
            color: root.plugged ? Theme.green : root.pct <= 20 ? Theme.red : root.current.color
            Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 200 } }
        }
    }

    Text {
        text: Lang.tr("Power mode")
        color: Theme.textTertiary
        font.family: Theme.fontFamily
        font.pixelSize: 10
        topPadding: 2
    }

    // The three modes, side by side; the active one lights up in its color.
    Row {
        id: modeRow
        width: parent.width
        spacing: 8
        Repeater {
            model: root.modes
            delegate: Rectangle {
                id: tile
                required property var modelData
                readonly property bool selected: PowerProfiles.profile === modelData.id
                readonly property bool usable: modelData.id !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile
                width: (modeRow.width - modeRow.spacing * 2) / 3
                height: 72
                radius: 12
                opacity: usable ? 1 : 0.4
                color: selected ? Qt.rgba(modelData.color.r, modelData.color.g, modelData.color.b, 0.18)
                     : tileMouse.containsMouse ? Theme.surfaceRaised : Theme.button
                border.width: 1
                border.color: selected ? Qt.rgba(modelData.color.r, modelData.color.g, modelData.color.b, 0.7) : Theme.border
                Behavior on color { ColorAnimation { duration: 150 } }
                Behavior on border.color { ColorAnimation { duration: 150 } }
                scale: tileMouse.pressed ? 0.96 : 1
                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                Column {
                    anchors.centerIn: parent
                    spacing: 7
                    BarIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: tile.modelData.icon
                        size: 20
                        color: tile.selected ? tile.modelData.color : Theme.textSecondary
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: tile.modelData.name
                        color: tile.selected ? Theme.text : Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: tile.selected ? Font.DemiBold : Font.Normal
                    }
                }
                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: tile.usable
                    cursorShape: Qt.PointingHandCursor
                    onClicked: PowerProfiles.profile = tile.modelData.id
                }
            }
        }
    }

    Text {
        width: parent.width
        wrapMode: Text.WordWrap
        text: root.current.hint
            + (PowerProfiles.holds.length > 0 ? " · " + Lang.trf("held by %1", PowerProfiles.holds.map(h => h.applicationId).join(", ")) : "")
        color: Theme.textSecondary
        font.family: Theme.fontFamily
        font.pixelSize: 11
    }

    BarButton {
        width: parent.width
        icon: "settings"
        text: Lang.tr("Battery settings")
        onClicked: {
            Quickshell.execDetached([Quickshell.env("HOME") + "/.config/quickshell/scripts/hyprsettings.sh", "battery"]);
            root.done();
        }
    }
}
