import QtQuick
import "../island/theme"

// A titled card holding setting rows, separated by hairlines.
Column {
    id: group
    property string title: ""
    property string footer: ""
    default property alias rows: box.data

    width: parent ? parent.width : 400
    spacing: 7

    Text {
        visible: group.title !== ""
        leftPadding: 4
        text: group.title
        color: Theme.textSecondary
        font.family: Theme.fontFamily
        font.pixelSize: 12
        font.weight: Font.DemiBold
    }
    Rectangle {
        width: parent.width
        height: box.implicitHeight
        radius: 12
        color: Theme.surface
        border.color: Theme.border
        border.width: 1
        clip: true
        Column {
            id: box
            width: parent.width
        }
    }
    Text {
        visible: group.footer !== ""
        width: parent.width
        leftPadding: 4
        rightPadding: 4
        text: group.footer
        color: Theme.textTertiary
        font.family: Theme.fontFamily
        font.pixelSize: 11
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
    }
}
