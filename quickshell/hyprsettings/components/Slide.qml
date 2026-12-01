import QtQuick
import QtQuick.Controls
import "../island/theme"

// Slider with its value on the right. `moved` fires while dragging,
// `committed` once on release (or on a click on the track).
Row {
    id: s
    property real from: 0
    property real to: 100
    property real stepSize: 1
    property real value: 0
    property int decimals: 0
    property string suffix: ""
    property var format: null
    property real sliderWidth: 200
    signal moved(real value)
    signal committed(real value)
    spacing: 10
    opacity: enabled ? 1 : 0.4

    function text(v) {
        if (s.format) return s.format(v)
        return v.toFixed(s.decimals) + s.suffix
    }

    Slider {
        id: slider
        anchors.verticalCenter: parent.verticalCenter
        width: s.sliderWidth
        height: 24
        padding: 0
        leftPadding: 9
        rightPadding: 9
        from: s.from
        to: s.to
        stepSize: s.stepSize
        snapMode: Slider.SnapAlways
        value: s.value
        onMoved: s.moved(value)
        onPressedChanged: if (!pressed) s.committed(value)
        background: Rectangle {
            x: slider.leftPadding
            y: slider.topPadding + slider.availableHeight / 2 - height / 2
            width: slider.availableWidth
            implicitHeight: 5
            height: 5
            radius: 3
            color: Theme.surfaceRaised
            Rectangle {
                width: slider.visualPosition * parent.width
                height: parent.height
                radius: 3
                color: Theme.accent
            }
        }
        handle: Rectangle {
            x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
            y: slider.topPadding + slider.availableHeight / 2 - height / 2
            implicitWidth: 18
            implicitHeight: 18
            width: 18
            height: 18
            radius: 9
            color: "white"
            border.color: Qt.rgba(0, 0, 0, 0.15)
        }
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        width: 58
        horizontalAlignment: Text.AlignRight
        text: s.text(slider.value)
        color: Theme.textSecondary
        font.family: Theme.fontFamily
        font.pixelSize: 12
        font.features: { "tnum": 1 }
    }
}
