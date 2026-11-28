import QtQuick

// Circular gauge with an animated arc and the value in the middle.
Item {
    id: ring

    property real value: 0               // 0..100
    property color color: "#64d2ff"
    property color track: Qt.rgba(1, 1, 1, 0.07)
    property real thickness: 8
    property string label: Math.round(value) + "%"
    property string caption: ""
    property color textColor: "#f5f5f7"
    property color captionColor: "#a1a1a6"
    property int labelSize: Math.round(width * 0.22)

    property real shown: value
    Behavior on shown { NumberAnimation { duration: 650; easing.type: Easing.OutCubic } }
    onShownChanged: canvas.requestPaint()
    onColorChanged: canvas.requestPaint()

    implicitWidth: 96
    implicitHeight: 96

    Canvas {
        id: canvas
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var r = Math.min(width, height) / 2 - ring.thickness / 2 - 1
            var cx = width / 2, cy = height / 2
            var start = Math.PI * 0.75, sweep = Math.PI * 1.5
            ctx.lineCap = "round"
            ctx.lineWidth = ring.thickness
            ctx.beginPath()
            ctx.arc(cx, cy, r, start, start + sweep)
            ctx.strokeStyle = ring.track
            ctx.stroke()
            var f = Math.max(0, Math.min(1, ring.shown / 100))
            if (f <= 0.001) return
            var c = ring.color
            var g = ctx.createLinearGradient(0, height, width, 0)
            g.addColorStop(0, Qt.rgba(c.r, c.g, c.b, 0.55))
            g.addColorStop(1, Qt.rgba(c.r, c.g, c.b, 1))
            ctx.beginPath()
            ctx.arc(cx, cy, r, start, start + sweep * f)
            ctx.strokeStyle = g
            ctx.stroke()
        }
    }

    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 2
        spacing: 0
        GlassLabel {
            anchors.horizontalCenter: parent.horizontalCenter
            text: ring.label
            color: ring.textColor
            font.pixelSize: ring.labelSize
            font.bold: true
        }
        GlassLabel {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: ring.caption !== ""
            text: ring.caption
            color: ring.captionColor
            font.pixelSize: Math.max(9, Math.round(ring.width * 0.1))
            font.letterSpacing: 1
        }
    }
}
