import QtQuick
import "../island/theme"

// One line in a Group: optional icon, label and hint on the left, the control on the right.
Item {
    id: row
    property string label: ""
    property string hint: ""
    property string icon: ""
    property color iconColor: Theme.accent
    property bool clickable: false
    property bool dim: false
    property real labelWidth: textCol.width
    default property alias control: slot.data
    signal clicked()

    width: parent ? parent.width : 400
    implicitHeight: Math.max(46, textCol.implicitHeight + 22, slot.childrenRect.height + 14)
    opacity: enabled ? 1 : 0.45

    Rectangle {
        anchors.fill: parent
        color: Theme.text
        opacity: row.clickable && area.containsMouse ? 0.045 : 0
    }
    Rectangle {
        visible: row.y > 0
        x: badge.visible ? 52 : 16
        width: parent.width - x
        height: 1
        color: Theme.border
    }
    MouseArea {
        id: area
        anchors.fill: parent
        enabled: row.clickable
        hoverEnabled: true
        cursorShape: row.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: row.clicked()
    }
    Rectangle {
        id: badge
        visible: row.icon !== ""
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        width: 26
        height: 26
        radius: 7
        color: row.iconColor
        Text {
            anchors.centerIn: parent
            text: row.icon
            color: "white"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 15
        }
    }
    Column {
        id: textCol
        anchors.left: badge.visible ? badge.right : parent.left
        anchors.leftMargin: badge.visible ? 12 : 16
        anchors.right: slot.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Text {
            width: parent.width
            text: row.label
            color: row.dim ? Theme.textSecondary : Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: 13
            elide: Text.ElideRight
        }
        Text {
            visible: row.hint !== ""
            width: parent.width
            text: row.hint
            color: Theme.textTertiary
            font.family: Theme.fontFamily
            font.pixelSize: 11
            wrapMode: Text.WordWrap
        }
    }
    Item {
        id: slot
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        width: childrenRect.width
        height: childrenRect.height
    }
}
