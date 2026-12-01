import QtQuick
import "../island/theme"

// Small status line (info, success or error).
Rectangle {
    id: n
    property string text: ""
    property string kind: "info"   // info | ok | error | warn
    readonly property color tone: kind === "ok" ? Theme.green : kind === "error" ? Theme.red : kind === "warn" ? Theme.orange : Theme.accent
    visible: text !== ""
    width: parent ? parent.width : 400
    height: visible ? label.implicitHeight + 16 : 0
    radius: 10
    color: Qt.rgba(tone.r, tone.g, tone.b, 0.13)
    border.color: Qt.rgba(tone.r, tone.g, tone.b, 0.35)
    Text {
        id: label
        anchors.verticalCenter: parent.verticalCenter
        x: 12
        width: parent.width - 24
        text: n.text
        color: Theme.text
        font.family: Theme.fontFamily
        font.pixelSize: 12
        wrapMode: Text.WordWrap
    }
}
