import QtQuick

// Thin rounded progress bar with an animated gradient fill.
Rectangle {
    id: bar

    property real value: 0               // 0..100
    property color fill: "#64d2ff"

    implicitHeight: 6
    radius: height / 2
    color: Qt.rgba(1, 1, 1, 0.07)

    Rectangle {
        height: parent.height
        radius: parent.radius
        width: Math.max(bar.value > 0 ? height : 0, parent.width * Math.min(1, Math.max(0, bar.value / 100)))
        Behavior on width { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.rgba(bar.fill.r, bar.fill.g, bar.fill.b, 0.6) }
            GradientStop { position: 1; color: bar.fill }
        }
    }
}
