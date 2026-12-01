import QtQuick
import "../components"
import "../services"
import "../island/theme"
import "../i18n"

Page {
    id: page
    title: Lang.tr("Latto Bar")
    subtitle: Lang.tr("Choose what the top bar shows, on which side and in what order. The bar updates right away.")

    // Labels are the formats applied to a sample time, so they follow the system locale.
    readonly property var clockFormats: ["HH:mm", "HH:mm:ss", "h:mm AP", "ddd HH:mm", "ddd d MMM HH:mm", "dd/MM HH:mm"]
        .map(f => ({ label: Qt.formatDateTime(new Date(2026, 11, 1, 14, 5, 9), f), value: f }))

    component ItemRow: SRow {
        id: r
        required property string itemId
        property int index: 0
        property int count: 1
        label: Lang.tr(BarLayout.label(itemId))
        icon: BarLayout.icon(itemId)
        iconColor: BarLayout.sideOf(itemId) === "hidden" ? "#636366" : "#ff9f0a"
        Row {
            spacing: 6
            Btn { visible: BarLayout.sideOf(r.itemId) !== "hidden"; icon: "\u{F0141}"; enabled: r.index > 0; onClicked: BarLayout.shift(r.itemId, -1) }
            Btn { visible: BarLayout.sideOf(r.itemId) !== "hidden"; icon: "\u{F0142}"; enabled: r.index < r.count - 1; onClicked: BarLayout.shift(r.itemId, 1) }
            Segmented {
                options: [{ label: Lang.tr("Left"), value: "left" }, { label: Lang.tr("Right"), value: "right" }, { label: Lang.tr("Hidden"), value: "hidden" }]
                current: BarLayout.sideOf(r.itemId)
                onPicked: v => BarLayout.moveTo(r.itemId, v)
            }
        }
    }

    // Small preview of the bar.
    Rectangle {
        width: parent.width
        height: 40
        radius: 12
        color: Theme.bar
        border.color: Theme.border
        Row {
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Repeater {
                model: BarLayout.left
                delegate: Text { required property string modelData; text: BarLayout.icon(modelData); color: Theme.textSecondary; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15 }
            }
        }
        Rectangle {
            anchors.centerIn: parent
            width: 120; height: 24; radius: 12
            color: "black"
            border.color: Theme.border
            Text { anchors.centerIn: parent; text: Lang.tr("island"); color: Theme.textTertiary; font.pixelSize: 10; font.family: Theme.fontFamily }
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Repeater {
                model: BarLayout.right
                delegate: Text {
                    required property string modelData
                    text: modelData === "clock" ? Qt.formatDateTime(new Date(), BarLayout.clockFormat) : BarLayout.icon(modelData)
                    color: Theme.textSecondary
                    font.family: modelData === "clock" ? Theme.fontFamily : "JetBrainsMono Nerd Font"
                    font.pixelSize: modelData === "clock" ? 12 : 15
                }
            }
        }
    }

    Group {
        title: Lang.tr("Left side")
        footer: BarLayout.left.length === 0 ? Lang.tr("Nothing on the left.") : ""
        Repeater {
            model: BarLayout.left
            delegate: ItemRow { required property string modelData; required property int index; itemId: modelData; count: BarLayout.left.length }
        }
    }
    Group {
        title: Lang.tr("Right side")
        footer: BarLayout.right.length === 0 ? Lang.tr("Nothing on the right.") : ""
        Repeater {
            model: BarLayout.right
            delegate: ItemRow { required property string modelData; required property int index; itemId: modelData; count: BarLayout.right.length }
        }
    }
    Group {
        title: Lang.tr("Hidden")
        footer: BarLayout.hidden().length === 0 ? Lang.tr("Everything is shown.") : ""
        Repeater {
            model: BarLayout.hidden()
            delegate: ItemRow { required property string modelData; itemId: modelData }
        }
    }
    Group {
        title: Lang.tr("Clock")
        SRow {
            label: Lang.tr("Time format")
            icon: "\u{F0150}"
            iconColor: "#ff9f0a"
            Combo { width: 200; options: page.clockFormats; current: BarLayout.clockFormat; onPicked: v => BarLayout.setClock(v) }
        }
    }
    Group {
        SRow {
            label: Lang.tr("Default layout")
            Btn { text: Lang.tr("Reset"); kind: "danger"; onClicked: BarLayout.resetDefaults() }
        }
        SRow {
            label: Lang.tr("Restart the bar")
            hint: Lang.tr("If something doesn't look right.")
            Btn { text: Lang.tr("Restart"); onClicked: Sh.detached(["sh", "-c", "latto restart 2>/dev/null || { pkill -f 'latto-bar/bar.qml'; sleep 0.5; setsid -f latto start >/dev/null 2>&1; }"]) }
        }
    }
}
