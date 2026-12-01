import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../../latto-island/services"
import "../../latto-island/theme"
import "../../i18n"

// iOS 27 battery, "Percentage On": a solid rounded pill with the number cut
// out of it in heavy type, and a small rounded cap. On the dark bar the pill
// is light and the number dark. The pill fills with the charge level; the
// empty part stays dimmed, and the number switches color where the fill ends.
// Green while charging or plugged in, red at 20% and below.
Item {
    id: root

    property real bodyHeight: 13
    readonly property real bodyWidth: Math.round(bodyHeight * 2.05)
    readonly property int pct: Math.max(0, Math.min(100, Battery.percent))
    readonly property bool plugged: Battery.status === "Charging" || Battery.status === "Full"
        || Battery.status === "Not charging"
    readonly property color fg: "#f5f5f7"
    readonly property color fillColor: plugged ? "#34c759" : pct <= 20 ? "#ff3b30" : fg
    readonly property color cutColor: Theme.bar
    property string timeInfo: ""
    property bool active: false
    signal clicked()

    visible: Battery.available
    implicitWidth: bodyWidth + cap.width + 3 + 14
    implicitHeight: 28

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 2
        anchors.bottomMargin: 2
        radius: 8
        color: root.active ? Theme.surfaceRaised : pointer.containsMouse ? Theme.button : "transparent"
        Behavior on color { ColorAnimation { duration: 120 } }
    }

    Item {
        id: battery
        anchors.centerIn: parent
        width: root.bodyWidth + cap.width + 1.5
        height: root.bodyHeight

        // Empty part of the pill.
        Rectangle {
            id: body
            width: root.bodyWidth
            height: root.bodyHeight
            radius: height * 0.36
            color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.32)
        }
        // Filled part: a full-size pill, cropped at the charge level.
        Item {
            id: fill
            width: body.width * root.pct / 100
            height: body.height
            clip: true
            Rectangle {
                width: body.width
                height: body.height
                radius: body.radius
                color: root.fillColor
                Behavior on color { ColorAnimation { duration: 200 } }
            }
            Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        }
        // Cap: a small rounded nub, detached from the body as on iOS 27.
        Rectangle {
            id: cap
            x: body.width + 1.5
            anchors.verticalCenter: body.verticalCenter
            width: Math.max(1.5, root.bodyHeight * 0.13)
            height: root.bodyHeight * 0.38
            radius: width / 2
            color: root.pct >= 100 ? root.fillColor : Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.4)
        }

        // The number: dark over the fill, light over the empty part.
        Item {
            anchors.fill: body
            clip: true
            Item {
                width: fill.width
                height: parent.height
                clip: true
                Text {
                    width: body.width; height: body.height
                    text: label.text; font: label.font
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: root.cutColor
                }
            }
            Item {
                x: fill.width
                width: body.width - fill.width
                height: parent.height
                clip: true
                Text {
                    x: -parent.x
                    width: body.width; height: body.height
                    text: label.text; font: label.font
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: root.fg
                }
            }
        }
        Text {
            id: label
            visible: false
            text: String(root.pct)
            font.family: "Adwaita Sans"
            font.pixelSize: root.pct >= 100 ? root.bodyHeight * 0.74 : root.bodyHeight * 0.82
            font.weight: Font.Black
            font.letterSpacing: -0.4
        }
    }

    Process {
        id: upower
        command: ["sh", "-c", "upower -i $(upower -e | grep -m1 BAT) 2>/dev/null | grep -E 'time to (empty|full)' | head -n1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const line = this.text.trim();
                const m = line.match(/time to (empty|full):\s*(.+)/);
                root.timeInfo = m ? (m[1] === "empty" ? "Autonomie restante : " : "Pleine dans : ") + m[2] : "";
            }
        }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: if (!upower.running) upower.running = true
        onClicked: root.clicked()
    }

    ToolTip {
        id: tip
        parent: root
        visible: pointer.containsMouse && !root.active
        text: Lang.trf("Battery %1% · ", root.pct) + Lang.tr(({ "Charging": "Charging", "Discharging": "On battery",
            "Full": "Charged", "Not charging": "Plugged in (charging paused)" })[Battery.status] || Battery.status)
            + (root.timeInfo ? "\n" + root.timeInfo : "")
        delay: 500
        timeout: 6000
        padding: 9
        topPadding: 6
        bottomPadding: 6
        y: root.height + 7
        contentItem: Text {
            text: tip.text
            color: Theme.textSecondary
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.weight: Font.Medium
        }
        background: Rectangle {
            radius: 8
            color: Theme.button
            border.width: 1
            border.color: Theme.border
        }
    }
}
