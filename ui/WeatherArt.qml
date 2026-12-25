import QtQuick

// The sky as a small coloured picture.
Canvas {
    id: art
    property string condition: ""
    property bool night: false
    readonly property string kind: /Sis|fog/i.test(condition) ? "fog" : /Yağmur|Sağanak|rain|shower/i.test(condition) ? "rain" : /Kar|snow/i.test(condition) ? "snow"
        : /Gök|thunder|storm/i.test(condition) ? "storm" : /Bulut|cloud/i.test(condition) ? "cloud" : "clear"
    antialiasing: true
    onKindChanged: requestPaint()
    onNightChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        if (width <= 0 || height <= 0) return
        const ctx = getContext("2d")
        ctx.reset()
        ctx.scale(width / 24, height / 24)
        const disc = (x, y, r, color) => { ctx.fillStyle = color; ctx.beginPath(); ctx.arc(x, y, r, 0, 2 * Math.PI); ctx.fill() }
        const stroke = (color, wide, ...p) => {
            ctx.strokeStyle = color; ctx.lineWidth = wide; ctx.lineCap = "round"; ctx.lineJoin = "round"
            ctx.beginPath(); ctx.moveTo(p[0], p[1])
            for (let i = 2; i < p.length; i += 2) ctx.lineTo(p[i], p[i + 1])
            ctx.stroke()
        }
        const light = (x, y, r) => {
            if (night) {
                disc(x, y, r, "#ffe08a")
                ctx.globalCompositeOperation = "destination-out"
                disc(x + r * 0.55, y - r * 0.35, r * 0.85, "#000000")
                ctx.globalCompositeOperation = "source-over"
                return
            }
            for (let i = 0; i < 8; i++) {
                const a = i * Math.PI / 4
                stroke("#ffb340", 1.7, x + Math.cos(a) * (r + 2), y + Math.sin(a) * (r + 2), x + Math.cos(a) * (r + 3.4), y + Math.sin(a) * (r + 3.4))
            }
            disc(x, y, r, "#ffcc33")
        }
        const cloud = (y, color) => {
            disc(8, y + 1, 4, color); disc(13, y - 1.6, 5.2, color); disc(17.6, y + 1.2, 3.8, color)
            ctx.fillStyle = color
            ctx.fillRect(8, y, 9.6, 5)
        }
        if (kind === "clear") { light(12, 12, 5.6); return }
        if (kind === "cloud") { light(16, 8, 4); cloud(14, "#f2f5fa"); return }
        cloud(9.5, kind === "storm" ? "#a9b4c6" : "#e3e9f2")
        if (kind === "rain") for (const x of [8, 12.5, 17]) stroke("#4db5ff", 1.8, x, 17.5, x - 1.3, 21)
        if (kind === "snow") for (const x of [8, 12.5, 17]) disc(x, x === 12.5 ? 20.6 : 18.4, 1.25, "#ffffff")
        if (kind === "fog") for (const y of [17.8, 21]) stroke("#c3cddb", 1.7, 5.5, y, 18.5, y)
        if (kind === "storm") stroke("#ffcc33", 1.9, 13.5, 15.5, 11, 18.7, 13.8, 18.7, 11.6, 22)
    }
}
