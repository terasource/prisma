import QtQuick

Canvas {
    id: symbol
    required property string name
    property color ink: "#eeeae5"
    property real weight: 1.75
    onWeightChanged: requestPaint()

    antialiasing: true
    onNameChanged: requestPaint()
    onInkChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        if (width <= 0 || height <= 0)
            return
        const ctx = getContext("2d")
        ctx.reset()
        ctx.clearRect(0, 0, width, height)
        ctx.scale(width / 24, height / 24)
        ctx.strokeStyle = ink
        ctx.lineWidth = weight
        ctx.lineCap = "round"
        ctx.lineJoin = "round"

        function line(...points) {
            ctx.beginPath()
            ctx.moveTo(points[0], points[1])
            for (let i = 2; i < points.length; i += 2)
                ctx.lineTo(points[i], points[i + 1])
            ctx.stroke()
        }
        function box(x, y, w, h, radius) {
            ctx.beginPath()
            ctx.roundedRect(x, y, w, h, radius, radius)
            ctx.stroke()
        }
        function circle(x, y, radius) {
            ctx.beginPath()
            ctx.arc(x, y, radius, 0, 2 * Math.PI)
            ctx.stroke()
        }

        function solid(...points) {
            ctx.fillStyle = ink
            ctx.beginPath()
            ctx.moveTo(points[0], points[1])
            for (let i = 2; i < points.length; i += 2)
                ctx.lineTo(points[i], points[i + 1])
            ctx.closePath()
            ctx.fill()
            ctx.stroke()
        }

        switch (name) {
        case "music":
            line(9, 17.5, 9, 5.5, 19.5, 3.5, 19.5, 15.5)
            circle(6.5, 17.5, 2.5)
            circle(17, 15.5, 2.5)
            break
        case "bell":
        case "bell-off":
            ctx.beginPath()
            ctx.moveTo(5, 17)
            ctx.quadraticCurveTo(7, 15, 7, 10)
            ctx.bezierCurveTo(7, 3.2, 17, 3.2, 17, 10)
            ctx.quadraticCurveTo(17, 15, 19, 17)
            ctx.closePath()
            ctx.stroke()
            line(10.5, 20.3, 13.5, 20.3)
            if (name === "bell-off") line(4, 3.5, 20, 20.5)
            break
        case "sliders":
            for (const [y, x] of [[6, 15.5], [12, 8.5], [18, 13.5]]) {
                line(3.5, y, x - 2.2, y)
                line(x + 2.2, y, 20.5, y)
                line(x, y - 2.2, x, y + 2.2)
            }
            break
        case "dots":
            ctx.fillStyle = ink
            for (const x of [5, 12, 19]) for (const y of [8, 16]) {
                ctx.beginPath()
                ctx.arc(x, y, 1.75, 0, 2 * Math.PI)
                ctx.fill()
            }
            break
        case "gear":
            circle(12, 12, 3.2)
            ctx.beginPath()
            for (let i = 0; i <= 48; i++) {
                const a = i * Math.PI / 24
                const reach = 7.8 + 1.15 * Math.max(-1, Math.min(1, 2.4 * Math.cos(8 * a)))
                if (i) ctx.lineTo(12 + Math.cos(a) * reach, 12 + Math.sin(a) * reach)
                else ctx.moveTo(12 + reach, 12)
            }
            ctx.closePath()
            ctx.stroke()
            break
        case "smile":
            circle(12, 12, 8.5)
            line(9, 9.2, 9, 10.4)
            line(15, 9.2, 15, 10.4)
            ctx.beginPath()
            ctx.arc(12, 12.6, 4.4, 0.15 * Math.PI, 0.85 * Math.PI)
            ctx.stroke()
            break
        case "arrow":
            line(5, 19, 18.5, 5.5)
            line(9.5, 5.2, 18.8, 5.2, 18.8, 14.5)
            break
        case "crop":
            line(7, 3, 7, 17, 21, 17)
            line(3, 7, 17, 7, 17, 21)
            break
        case "box":
            line(4.5, 6.5, 19.5, 6.5, 19.5, 17.5, 4.5, 17.5, 4.5, 6.5)
            break
        case "marker":
            line(4, 20, 13, 20)
            line(8, 15.5, 16, 5, 19.5, 8, 11, 17.5, 7, 17.8, 8, 15.5)
            break
        case "redact":
            ctx.fillStyle = ink
            ctx.fillRect(4, 6, 16, 12)
            break
        case "blur":
            ctx.fillStyle = ink
            for (const [x, y] of [[4, 4], [12, 4], [8, 8], [16, 8], [4, 12], [12, 12], [8, 16], [16, 16]]) ctx.fillRect(x, y, 4, 4)
            break
        case "number":
            circle(12, 12, 8.5)
            line(10, 9.4, 12.4, 7.8, 12.4, 16.2)
            break
        case "selectAll":
            ctx.setLineDash([3, 3])
            box(3, 3, 18, 18, 2)
            ctx.setLineDash([])
            box(8, 8, 8, 8, 1)
            break
        case "copy":
            box(9, 9, 12, 12, 2)
            line(6, 15, 3, 15, 3, 3, 15, 3, 15, 6)
            break
        case "redo":
        case "undo":
            if (name === "redo") { ctx.translate(24, 0); ctx.scale(-1, 1) }
            line(8.5, 5, 4.5, 9, 8.5, 13)
            ctx.beginPath()
            ctx.moveTo(5, 9)
            ctx.lineTo(14, 9)
            ctx.bezierCurveTo(21.5, 9, 21.5, 18.5, 14, 18.5)
            ctx.lineTo(9, 18.5)
            ctx.stroke()
            break
        case "rewind":
            solid(11, 6.5, 11, 17.5, 3, 12)
            solid(20.5, 6.5, 20.5, 17.5, 12.5, 12)
            break
        case "fast-forward":
            solid(3.5, 6.5, 3.5, 17.5, 11.5, 12)
            solid(13, 6.5, 13, 17.5, 21, 12)
            break
        case "play-filled":
            solid(7, 4.5, 7, 19.5, 19.5, 12)
            break
        case "pause-filled":
            solid(6.5, 5.5, 8.5, 5.5, 8.5, 18.5, 6.5, 18.5)
            solid(15.5, 5.5, 17.5, 5.5, 17.5, 18.5, 15.5, 18.5)
            break
        case "minus":
            line(6, 12, 18, 12)
            break
        case "dot":
            ctx.fillStyle = ink
            ctx.beginPath()
            ctx.arc(12, 12, 7, 0, 2 * Math.PI)
            ctx.fill()
            break
        case "camera":
            box(3, 7, 18, 12.5, 3)
            line(8, 7, 9.5, 4.5, 14.5, 4.5, 16, 7)
            circle(12, 13, 3.4)
            break
        case "scissors":
            circle(6, 6.5, 2.6)
            circle(6, 17.5, 2.6)
            line(8.2, 8, 20, 16.5)
            line(8.2, 16, 20, 7.5)
            break
        case "wifi":
            ctx.beginPath()
            ctx.arc(12, 18, 12, -2.38, -0.76)
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(12, 18, 7, -2.38, -0.76)
            ctx.stroke()
            circle(12, 18, 1)
            break
        case "bluetooth":
            line(6, 7, 17, 16, 11, 21, 11, 3, 17, 8, 6, 17)
            break
        case "night":
            ctx.beginPath()
            ctx.moveTo(14, 3)
            ctx.bezierCurveTo(1, 3, 1, 21, 14, 21)
            ctx.quadraticCurveTo(19, 21, 21, 16)
            ctx.bezierCurveTo(12, 18, 8, 8, 14, 3)
            ctx.stroke()
            break
        case "microphone":
        case "mic-muted":
            box(9, 3, 6, 11, 3)
            ctx.beginPath()
            ctx.arc(12, 11, 6, 0, Math.PI)
            ctx.stroke()
            line(12, 17, 12, 21)
            line(9, 21, 15, 21)
            if (name === "mic-muted") line(3, 3, 21, 21)
            break
        case "phone":
            box(6.5, 2.5, 11, 19, 2.5)
            line(11, 18, 13, 18)
            break
        case "sun":
            circle(12, 12, 4)
            for (let i = 0; i < 8; i++) {
                const a = i * Math.PI / 4
                line(12 + Math.cos(a) * 7, 12 + Math.sin(a) * 7, 12 + Math.cos(a) * 9, 12 + Math.sin(a) * 9)
            }
            break
        case "cup":
            line(5, 9, 5, 15.5, 7.5, 18.5, 13.5, 18.5, 16, 15.5, 16, 9, 5, 9)
            ctx.beginPath()
            ctx.arc(16.4, 12.6, 2.6, -Math.PI / 2, Math.PI / 2)
            ctx.stroke()
            line(8.5, 6, 8.5, 4)
            line(12.5, 6, 12.5, 4)
            break
        case "pencil":
            line(5, 19, 5.8, 15.2, 15.8, 5.2, 18.8, 8.2, 8.8, 18.2, 5, 19)
            line(13.6, 7.4, 16.6, 10.4)
            break
        case "apps":
            ctx.fillStyle = ink
            for (const x of [3.6, 9.9, 16.2]) for (const y of [3.6, 9.9, 16.2]) {
                ctx.beginPath()
                ctx.roundedRect(x, y, 4.2, 4.2, 1.3, 1.3)
                ctx.fill()
            }
            break
        case "list":
            for (const y of [6, 12, 18]) {
                circle(5, y, 0.8)
                line(9, y, 19, y)
            }
            break
        case "grid":
            for (const x of [4, 13]) for (const y of [4, 13]) box(x, y, 6, 6, 1.5)
            break
        case "forward":
            line(9.5, 5, 16.5, 12, 9.5, 19)
            break
        case "lock":
            box(5.5, 10.5, 13, 10, 2.4)
            ctx.beginPath()
            ctx.arc(12, 9.5, 4, Math.PI, 0)
            ctx.stroke()
            line(8, 9.5, 8, 10.5)
            line(16, 9.5, 16, 10.5)
            line(12, 14.5, 12, 16.5)
            break
        case "pin":
            line(9, 3.5, 15, 3.5)
            line(10, 3.5, 10, 9.5, 7, 13.5, 17, 13.5, 14, 9.5, 14, 3.5)
            line(12, 13.5, 12, 20.5)
            break
        case "settings":
            line(4, 7.5, 13, 7.5)
            line(18.5, 7.5, 20, 7.5)
            circle(15.8, 7.5, 2.5)
            line(4, 16.5, 5.5, 16.5)
            line(11, 16.5, 20, 16.5)
            circle(8.2, 16.5, 2.5)
            break
        case "back":
            line(14.5, 5, 7.5, 12, 14.5, 19)
            break
        case "plus":
            line(12, 5, 12, 19)
            line(5, 12, 19, 12)
            break
        case "trash":
            line(4, 7, 20, 7)
            box(7, 7, 10, 13, 2)
            line(10, 4, 14, 4)
            break
        case "search":
            circle(10.5, 10.5, 5.7)
            line(15, 15, 20, 20)
            break
        case "globe":
            circle(12, 12, 8)
            line(4, 12, 20, 12)
            ctx.beginPath()
            ctx.ellipse(8, 4, 8, 16)
            ctx.stroke()
            break
        case "folder":
            line(4, 18.5, 4, 6, 10, 6, 12, 8.5, 20, 8.5, 19, 18.5, 4, 18.5)
            line(4, 10.5, 19.5, 10.5)
            break
        case "terminal":
            box(3.5, 5.5, 17, 13, 3)
            line(7, 9, 10.5, 12, 7, 15)
            line(13, 15, 17, 15)
            break
        case "editor":
            box(5, 3.5, 14, 17, 2.5)
            line(8.5, 8.5, 15.5, 8.5)
            line(8.5, 12, 15.5, 12)
            line(8.5, 15.5, 12.5, 15.5)
            break
        case "layouts":
            box(4, 4.5, 16, 15, 3)
            line(10.5, 4.5, 10.5, 19.5)
            line(10.5, 11, 20, 11)
            break
        case "windows":
            box(4.5, 9, 12.5, 10.5, 2)
            line(8.5, 6, 8.5, 4.5, 20, 4.5, 20, 15, 19, 15)
            break
        case "appearance":
            line(12, 3.5, 19, 12, 12, 20.5, 5, 12, 12, 3.5)
            line(12, 3.5, 12, 20.5)
            break
        case "volume":
        case "muted":
            line(3.5, 9.5, 7.5, 9.5, 12.5, 5, 12.5, 19, 7.5, 14.5, 3.5, 14.5, 3.5, 9.5)
            if (name === "muted") {
                line(16, 9.5, 20.5, 14.5)
                line(16, 14.5, 20.5, 9.5)
            } else {
                ctx.beginPath()
                ctx.arc(12.5, 12, 5, -0.78, 0.78)
                ctx.stroke()
                ctx.beginPath()
                ctx.arc(12.5, 12, 8, -0.78, 0.78)
                ctx.stroke()
            }
            break
        case "calendar":
            box(4, 6, 16, 14, 3)
            line(4, 10, 20, 10)
            line(8, 4, 8, 7)
            line(16, 4, 16, 7)
            break
        case "cpu":
            box(6, 6, 12, 12, 2.5)
            box(9, 9, 6, 6, 1)
            for (const pin of [9, 15]) {
                line(pin, 3.5, pin, 6)
                line(pin, 18, pin, 20.5)
                line(3.5, pin, 6, pin)
                line(18, pin, 20.5, pin)
            }
            break
        case "heart":
            ctx.beginPath()
            ctx.moveTo(12, 19.5)
            ctx.bezierCurveTo(4, 14, 3.5, 10.5, 3.5, 9)
            ctx.bezierCurveTo(3.5, 4.5, 9.5, 3.2, 12, 7.5)
            ctx.bezierCurveTo(14.5, 3.2, 20.5, 4.5, 20.5, 9)
            ctx.bezierCurveTo(20.5, 10.5, 20, 14, 12, 19.5)
            ctx.closePath()
            ctx.stroke()
            break
        case "heat":
            ctx.beginPath()
            ctx.arc(12, 16.5, 4, -Math.PI * 0.27, Math.PI * 1.27)
            ctx.lineTo(9.2, 6.2)
            ctx.arc(12, 6.2, 2.8, Math.PI, 0)
            ctx.closePath()
            ctx.stroke()
            line(12, 9.5, 12, 16.5)
            circle(12, 16.5, 1)
            break
        case "memory":
            box(3.5, 7, 17, 10, 2)
            line(7, 11, 7, 14)
            line(12, 11, 12, 14)
            line(17, 11, 17, 14)
            line(8, 17, 8, 19)
            line(16, 17, 16, 19)
            break
        case "tokens":
            box(4, 4.5, 16, 15, 3)
            line(8, 9, 16, 9)
            line(8, 12.5, 13, 12.5)
            line(8, 16, 15, 16)
            break
        case "claude": {
            const lengths = [9, 7, 9, 8, 9, 7, 9, 8, 9, 7, 9, 8];
            ctx.lineWidth = 2.12;
            for (let i = 0; i < lengths.length; ++i) {
                const angle = (i * 2 + 0.45) * Math.PI / lengths.length;
                const x = Math.cos(angle);
                const y = Math.sin(angle);
                line(12 + 2.1 * x, 12 + 2.1 * y, 12 + lengths[i] * x, 12 + lengths[i] * y);
            }
            break;
        }
        case "codex":
            box(3.5, 4.5, 17, 15, 4.5)
            line(7.5, 9, 11, 12, 7.5, 15)
            line(13.5, 15, 16.5, 15)
            break
        case "spark":
            line(12, 3.5, 14.4, 9.6, 20.5, 12, 14.4, 14.4, 12, 20.5, 9.6, 14.4, 3.5, 12, 9.6, 9.6, 12, 3.5)
            break
        case "gemini": {
            const shine = ctx.createLinearGradient(3, 22, 19, 3)
            shine.addColorStop(0, "#93adff")
            shine.addColorStop(0.52, "#bbb5ff")
            shine.addColorStop(1, "#a4e4fa")
            ctx.fillStyle = shine
            ctx.beginPath()
            ctx.moveTo(12, 1.5)
            ctx.quadraticCurveTo(13.9, 10.1, 22.5, 12)
            ctx.quadraticCurveTo(13.9, 13.9, 12, 22.5)
            ctx.quadraticCurveTo(10.1, 13.9, 1.5, 12)
            ctx.quadraticCurveTo(10.1, 10.1, 12, 1.5)
            ctx.closePath()
            ctx.fill()
            break
        }
        case "refresh":
            ctx.beginPath()
            ctx.arc(12, 12, 7, -0.78, 4.4)
            ctx.stroke()
            line(17, 4.5, 17, 8.5, 13, 8.5)
            break
        case "battery":
        case "charging":
            box(3, 7, 16.5, 10, 2.5)
            line(22, 10, 22, 14)
            if (name === "charging")
                line(12.5, 9, 9.5, 12.4, 13, 12.4, 10.5, 15)
            else
                line(7, 12, 15.5, 12)
            break
        case "clock":
            circle(12, 12, 8)
            line(12, 7, 12, 12, 16, 14)
            break
        case "timer":
            circle(12, 13, 7)
            line(10, 3, 14, 3)
            line(12, 9, 12, 13, 15, 14.5)
            break
        case "history":
            ctx.beginPath()
            ctx.arc(12, 12, 7, -2.45, 3.0)
            ctx.stroke()
            line(4.5, 5, 4.5, 10, 9.5, 10)
            line(12, 8, 12, 12, 15, 14)
            break
        case "power":
            ctx.beginPath()
            ctx.arc(12, 12.2, 7, -0.85, 3.99)
            ctx.stroke()
            line(12, 3.8, 12, 11)
            break
        case "picture":
            box(3, 5, 18, 14, 3)
            circle(15.7, 9.2, 1.15)
            line(4, 16, 9, 11, 13.2, 15.2, 16, 13, 20, 16.5)
            break
        case "weather":
            circle(12, 12, 4)
            line(12, 2.5, 12, 5)
            line(12, 19, 12, 21.5)
            line(2.5, 12, 5, 12)
            line(19, 12, 21.5, 12)
            line(5.4, 5.4, 7.2, 7.2)
            line(16.8, 16.8, 18.6, 18.6)
            line(5.4, 18.6, 7.2, 16.8)
            line(16.8, 7.2, 18.6, 5.4)
            break
        case "headphones":
            ctx.beginPath()
            ctx.arc(12, 13, 8, Math.PI, 0)
            ctx.stroke()
            ctx.beginPath()
            ctx.roundedRect(3, 13, 4.5, 7, 1.6, 1.6)
            ctx.roundedRect(16.5, 13, 4.5, 7, 1.6, 1.6)
            ctx.stroke()
            break
        case "record":
            circle(12, 12, 8)
            ctx.beginPath()
            ctx.arc(12, 12, 3.6, 0, 2 * Math.PI)
            ctx.fillStyle = ctx.strokeStyle
            ctx.fill()
            break
        case "stop":
            box(6.5, 6.5, 11, 11, 2)
            break
        case "download":
            line(12, 4, 12, 14.5)
            line(7.5, 10.5, 12, 15, 16.5, 10.5)
            line(4.5, 16, 4.5, 20, 19.5, 20, 19.5, 16)
            break
        case "snap-left":
        case "snap-right":
        case "maximize":
            box(3.5, 5, 17, 14, 2.5)
            ctx.fillStyle = ctx.strokeStyle
            ctx.beginPath()
            ctx.roundedRect(name === "snap-right" ? 12.5 : 6, 7.5, name === "maximize" ? 12 : 5.5, 9, 1, 1)
            ctx.fill()
            break
        case "dropper":
            line(4, 20, 5, 16, 13.5, 7.5, 16.5, 10.5, 8, 19, 4, 20)
            line(12, 6, 18, 12)
            line(15, 9, 18.5, 5.5)
            break
        case "scan":
            line(4, 8, 4, 4, 8, 4)
            line(16, 4, 20, 4, 20, 8)
            line(20, 16, 20, 20, 16, 20)
            line(8, 20, 4, 20, 4, 16)
            line(8, 9, 16, 9)
            line(12, 9, 12, 16)
            break
        case "note":
            line(14, 20, 4.5, 20, 4.5, 4.5, 19.5, 4.5, 19.5, 14.5, 14, 20)
            line(14, 20, 14, 14.5, 19.5, 14.5)
            line(8, 9, 16, 9)
            break
        case "clipboard":
            ctx.beginPath()
            ctx.roundedRect(5, 5, 14, 16, 2.4, 2.4)
            ctx.roundedRect(9, 3, 6, 4, 1.2, 1.2)
            ctx.stroke()
            line(9, 12, 15, 12)
            line(9, 16, 13, 16)
            break
        case "text":
            line(5, 7, 19, 7)
            line(5, 12, 19, 12)
            line(5, 17, 13, 17)
            break
        case "link":
            ctx.beginPath()
            ctx.roundedRect(2.5, 8.5, 10.5, 7, 3.5, 3.5)
            ctx.roundedRect(11, 8.5, 10.5, 7, 3.5, 3.5)
            ctx.stroke()
            break
        case "calculator":
            ctx.beginPath()
            ctx.roundedRect(5, 3, 14, 18, 2.4, 2.4)
            ctx.stroke()
            line(8.5, 7.5, 15.5, 7.5)
            for (const [x, y] of [[9, 12], [12, 12], [15, 12], [9, 16.5], [12, 16.5], [15, 16.5]]) circle(x, y, 0.5)
            break
        case "currency":
            circle(12, 12, 8.5)
            line(15, 8.8, 10.6, 8.8, 9.4, 10.3, 10.6, 12, 13.4, 12, 14.6, 13.7, 13.4, 15.2, 9, 15.2)
            line(12, 6.8, 12, 17.2)
            break
        case "ruler":
            ctx.beginPath()
            ctx.roundedRect(2.5, 8, 19, 8, 1.6, 1.6)
            ctx.stroke()
            for (const x of [6.5, 10.2, 13.8, 17.5]) line(x, 8, x, 11.5)
            break
        case "gamepad":
            ctx.beginPath()
            ctx.roundedRect(2.5, 7, 19, 10.5, 5, 5)
            ctx.stroke()
            line(6.2, 12.2, 10.2, 12.2)
            line(8.2, 10.2, 8.2, 14.2)
            circle(15.2, 13.4, 0.7)
            circle(17.6, 11, 0.7)
            break
        case "disc":
            circle(12, 12, 8)
            circle(12, 12, 2)
            break
        case "pause":
            line(9, 5, 9, 19)
            line(15, 5, 15, 19)
            break
        case "next":
            line(6, 5, 15, 12, 6, 19, 6, 5)
            line(18, 5, 18, 19)
            break
        case "previous":
            line(18, 5, 9, 12, 18, 19, 18, 5)
            line(6, 5, 6, 19)
            break
        case "play":
            line(8, 5.5, 18, 12, 8, 18.5, 8, 5.5)
            break
        case "up":
            line(6.5, 14.5, 12, 9, 17.5, 14.5)
            break
        case "down":
            line(6.5, 9, 12, 14.5, 17.5, 9)
            break
        case "check":
            line(5, 12, 10, 17, 19, 7)
            break
        case "close":
            line(6.5, 6.5, 17.5, 17.5)
            line(17.5, 6.5, 6.5, 17.5)
            break
        }
    }
}
