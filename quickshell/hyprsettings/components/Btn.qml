import QtQuick
import "../island/theme"

// Push button. kind: "normal", "primary" or "danger".
Rectangle {
    id: b
    property string text: ""
    property string icon: ""
    property string kind: "normal"
    property bool busy: false
    signal clicked()
    implicitWidth: content.implicitWidth + 24
    implicitHeight: 28
    radius: 8
    opacity: enabled ? 1 : 0.45
    color: kind === "primary" ? (area.containsMouse ? Qt.lighter(Theme.accent, 1.12) : Theme.accent)
        : kind === "danger" ? (area.containsMouse ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.3) : Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.18))
        : (area.containsMouse ? Theme.surfaceRaised : Theme.button)
    border.color: Theme.border
    Behavior on color { ColorAnimation { duration: 120 } }

    Row {
        id: content
        anchors.centerIn: parent
        spacing: 6
        Text {
            visible: b.icon !== "" || b.busy
            anchors.verticalCenter: parent.verticalCenter
            text: b.busy ? "\u{F0453}" : b.icon
            color: label.color
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 14
            RotationAnimation on rotation { running: b.busy; loops: Animation.Infinite; from: 0; to: 360; duration: 900 }
        }
        Text {
            id: label
            visible: b.text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: b.text
            color: b.kind === "primary" ? "white" : b.kind === "danger" ? Theme.red : Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.weight: b.kind === "primary" ? Font.DemiBold : Font.Normal
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: if (!b.busy) b.clicked()
    }
}
