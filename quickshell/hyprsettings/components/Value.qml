import QtQuick
import "../island/theme"

// Read-only value on the right of a row.
Text {
    color: Theme.textSecondary
    font.family: Theme.fontFamily
    font.pixelSize: 12
    horizontalAlignment: Text.AlignRight
    elide: Text.ElideMiddle
}
