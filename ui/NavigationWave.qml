import QtQuick
import "."

// A narrow light trail behind the tabs. Only the hovered band creates this canvas.
Canvas {
    id: ribbon
    required property real cursorX
    property real phase: 0
    onCursorXChanged: requestPaint()
    Timer {
        interval: 40
        repeat: true
        running: ribbon.visible && !Look.motionOff && (ribbon.Window.window?.visible ?? false)
        onTriggered: {
            ribbon.phase = (ribbon.phase + 0.12) % (Math.PI * 2)
            ribbon.requestPaint()
        }
    }
    onPaint: {
        const ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        if (width < 1) return
        const tint = ctx.createLinearGradient(cursorX - 108, 0, cursorX + 108, 0)
        tint.addColorStop(0, "transparent")
        tint.addColorStop(0.25, "#a079ff")
        tint.addColorStop(0.5, Look.light ? "#087fa3" : "#50fce9")
        tint.addColorStop(0.75, "#ff63ab")
        tint.addColorStop(1, "transparent")
        ctx.strokeStyle = tint
        ctx.lineCap = "round"
        ctx.beginPath()
        const start = Math.max(0, cursorX - 108)
        for (let x = start; x <= Math.min(width, cursorX + 108); x += 3) {
            const dx = x - cursorX
            const y = height * 0.5 + Math.sin(dx * 0.052 - phase) * 9 * Math.cos(dx * 0.015)
            if (x === start) ctx.moveTo(x, y)
            else ctx.lineTo(x, y)
        }
        for (const weight of [16, 8, 3, 1]) {
            ctx.globalAlpha = weight === 1 ? 0.65 : 0.11
            ctx.lineWidth = weight
            ctx.stroke()
        }
    }
}
