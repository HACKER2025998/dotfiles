import QtQuick
import "../island/theme"

// iOS-style switch. Controlled: shows `checked`, emits toggled(newValue).
Item {
    id: sw
    property bool checked: false
    signal toggled(bool value)
    width: 42
    height: 24
    opacity: enabled ? 1 : 0.4

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: sw.checked ? Theme.green : Theme.surfaceRaised
        border.color: Theme.border
        Behavior on color { ColorAnimation { duration: 160 } }
    }
    Rectangle {
        width: 20
        height: 20
        radius: 10
        y: 2
        x: sw.checked ? sw.width - width - 2 : 2
        color: "white"
        Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: sw.toggled(!sw.checked)
    }
}
