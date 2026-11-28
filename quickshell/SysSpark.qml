import QtQuick

// Smooth area sparkline. values: numbers; max: top of the scale (0 = auto).
Canvas {
    id: spark

    property var values: []
    property real max: 100
    property color color: "#64d2ff"
    property real lineWidth: 1.6

    onValuesChanged: requestPaint()
    onColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var v = values || []
        if (v.length < 2 || width <= 0 || height <= 0) return
        var top = max > 0 ? max : Math.max(1, Math.max.apply(null, v) * 1.15)
        var pad = lineWidth
        var h = height - 2 * pad
        var step = width / (v.length - 1)
        var pts = v.map((x, i) => ({ x: i * step, y: pad + h - Math.min(1, Math.max(0, x / top)) * h }))

        function path() {
            ctx.moveTo(pts[0].x, pts[0].y)
            for (var i = 1; i < pts.length; i++) {
                var mx = (pts[i - 1].x + pts[i].x) / 2
                ctx.bezierCurveTo(mx, pts[i - 1].y, mx, pts[i].y, pts[i].x, pts[i].y)
            }
        }

        var c = spark.color
        var grad = ctx.createLinearGradient(0, 0, 0, height)
        grad.addColorStop(0, Qt.rgba(c.r, c.g, c.b, 0.38))
        grad.addColorStop(1, Qt.rgba(c.r, c.g, c.b, 0))
        ctx.beginPath()
        path()
        ctx.lineTo(width, height)
        ctx.lineTo(0, height)
        ctx.closePath()
        ctx.fillStyle = grad
        ctx.fill()

        ctx.beginPath()
        path()
        ctx.lineWidth = lineWidth
        ctx.lineJoin = "round"
        ctx.strokeStyle = Qt.rgba(c.r, c.g, c.b, 0.95)
        ctx.stroke()

        var last = pts[pts.length - 1]
        ctx.beginPath()
        ctx.arc(last.x - 2, last.y, 2.4, 0, Math.PI * 2)
        ctx.fillStyle = Qt.rgba(c.r, c.g, c.b, 1)
        ctx.fill()
    }
}
