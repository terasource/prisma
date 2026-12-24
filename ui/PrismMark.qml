import QtQuick

Canvas {
    id: mark
    property color tint: "#c9c5ff"
    onTintChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    antialiasing: true

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        ctx.clearRect(0, 0, width, height)
        ctx.scale(width / 24, height / 24)

        function facet(color, points) {
            ctx.beginPath()
            ctx.moveTo(points[0], points[1])
            for (let i = 2; i < points.length; i += 2)
                ctx.lineTo(points[i], points[i + 1])
            ctx.closePath()
            ctx.fillStyle = color
            ctx.fill()
        }

        facet("#f4f3ff", [12, 2, 21, 9, 12, 12, 3, 9])
        facet(mark.tint, [2.8, 10.5, 11.2, 13.2, 11.2, 21.7])
        facet(Qt.darker(mark.tint, 1.45), [21.2, 10.5, 12.8, 13.2, 12.8, 21.7])
    }
}
