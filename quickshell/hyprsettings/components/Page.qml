import QtQuick
import QtQuick.Controls
import "../island/theme"

// A scrolling settings page: big title, optional subtitle, then the groups.
Flickable {
    id: page
    property string title: ""
    property string subtitle: ""
    default property alias content: col.data

    contentWidth: width
    contentHeight: col.implicitHeight + 64
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickDeceleration: 4000
    maximumFlickVelocity: 3200
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    Column {
        id: col
        x: 32
        y: 26
        width: Math.min(page.width - 64, 760)
        spacing: 22

        Column {
            width: parent.width
            spacing: 4
            Text {
                text: page.title
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: 26
                font.weight: Font.Bold
            }
            Text {
                visible: page.subtitle !== ""
                width: parent.width
                text: page.subtitle
                color: Theme.textSecondary
                font.family: Theme.fontFamily
                font.pixelSize: 13
                wrapMode: Text.WordWrap
            }
        }
    }
}
