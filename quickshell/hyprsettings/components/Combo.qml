import QtQuick
import QtQuick.Controls
import "../island/theme"

// Drop-down list. options: [{label, value}] or plain strings.
ComboBox {
    id: c
    property var options: []
    property var current
    signal picked(var value)

    function val(o) { return typeof o === "object" ? o.value : o }
    function lab(o) { return typeof o === "object" ? o.label : String(o) }

    implicitWidth: 220
    implicitHeight: 30
    model: options.map(o => lab(o))
    currentIndex: options.findIndex(o => val(o) === current)
    displayText: currentIndex >= 0 ? lab(options[currentIndex]) : (current === undefined ? "—" : String(current))
    onActivated: index => picked(val(options[index]))
    font.family: Theme.fontFamily
    font.pixelSize: 12

    background: Rectangle {
        radius: 8
        color: c.hovered ? Theme.surfaceRaised : Theme.button
        border.color: c.visualFocus ? Theme.accent : Theme.border
    }
    contentItem: Text {
        leftPadding: 10
        rightPadding: 26
        text: c.displayText
        color: Theme.text
        font: c.font
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    indicator: Text {
        x: c.width - width - 9
        anchors.verticalCenter: parent.verticalCenter
        text: "\u{F0140}"
        color: Theme.textSecondary
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 14
    }
    delegate: ItemDelegate {
        id: d
        required property int index
        required property var modelData
        width: c.popup.width - 8
        x: 4
        height: 30
        highlighted: c.highlightedIndex === index
        contentItem: Text {
            text: d.modelData
            color: d.index === c.currentIndex ? Theme.accent : Theme.text
            font: c.font
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        background: Rectangle {
            radius: 6
            color: d.highlighted ? Theme.surfaceRaised : "transparent"
        }
    }
    popup: Popup {
        y: c.height + 4
        width: Math.max(c.width, 180)
        implicitHeight: Math.min(contentItem.implicitHeight + 8, 320)
        padding: 4
        contentItem: ListView {
            clip: true
            implicitHeight: contentHeight
            model: c.popup.visible ? c.delegateModel : null
            currentIndex: c.highlightedIndex
            ScrollBar.vertical: ScrollBar {}
        }
        background: Rectangle {
            radius: 10
            color: Theme.popover
            border.color: Theme.border
        }
    }
}
