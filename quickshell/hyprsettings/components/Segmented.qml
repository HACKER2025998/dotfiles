import QtQuick
import "../island/theme"

// Segmented control. options: [{label, value}] or plain strings.
Rectangle {
    id: seg
    property var options: []
    property var current
    signal picked(var value)
    implicitWidth: row.implicitWidth + 4
    implicitHeight: 28
    radius: 8
    color: Theme.surfaceRaised
    opacity: enabled ? 1 : 0.4

    function val(o) { return typeof o === "object" ? o.value : o }
    function lab(o) { return typeof o === "object" ? o.label : String(o) }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 2
        Repeater {
            model: seg.options
            delegate: Rectangle {
                id: opt
                required property var modelData
                readonly property bool on: seg.val(modelData) === seg.current
                width: Math.max(44, label.implicitWidth + 20)
                height: 24
                radius: 6
                color: on ? Theme.accent : optArea.containsMouse ? Theme.button : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }
                Text {
                    id: label
                    anchors.centerIn: parent
                    text: seg.lab(opt.modelData)
                    color: opt.on ? "white" : Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: opt.on ? Font.DemiBold : Font.Normal
                }
                MouseArea {
                    id: optArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: seg.picked(seg.val(opt.modelData))
                }
            }
        }
    }
}
