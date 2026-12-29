import QtQuick
import "."

// Read-only circular readout. LevelInput remains the single interactive slider,
// so keyboard, wheel and device write throttling behave identically in all themes.
Item {
    id: ring
    objectName: "levelRing"
    required property real share
    required property bool available
    required property string symbol
    property string caption: ""
    readonly property color accent: Look.bright || Look.ink
    readonly property color track: Look.chip
    readonly property int diameter: Math.max(0, Math.min(caption ? 88 : 72, height - (caption ? 4 : 3) * Look.gap, width - 2 * Look.inset))
    Canvas {
        id: arc
        width: ring.diameter; height: width
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top; anchors.topMargin: Look.gap
        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            if (width < 12) return
            const radius = (width - 8) / 2
            const start = Math.PI * 0.75
            const sweep = Math.PI * 1.5
            ctx.lineWidth = 5; ctx.lineCap = "round"
            ctx.strokeStyle = ring.track
            ctx.beginPath(); ctx.arc(width / 2, height / 2, radius, start, start + sweep); ctx.stroke()
            if (ring.available && ring.share > 0) {
                ctx.strokeStyle = ring.accent
                ctx.beginPath(); ctx.arc(width / 2, height / 2, radius, start, start + sweep * ring.share); ctx.stroke()
            }
        }
        Connections {
            target: ring
            function onShareChanged() { arc.requestPaint() }
            function onAccentChanged() { arc.requestPaint() }
            function onTrackChanged() { arc.requestPaint() }
            function onAvailableChanged() { arc.requestPaint() }
        }
        Text {
            anchors.centerIn: parent
            objectName: "levelRingReading"
            text: ring.available ? Math.round(ring.share * 100) + (ring.caption ? "" : "%") : "—"
            color: Look.ink
            font { family: Look.family; pixelSize: ring.caption ? Look.type(22) : Look.headingSize; weight: Font.DemiBold; features: ({ "tnum": 1 }) }
        }
        SymbolIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: Look.unit
            width: 14; height: 14; name: ring.symbol; ink: Look.quiet
        }
    }
    Text {
        visible: !!ring.caption
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Look.unit
        width: parent.width - 2 * Look.unit
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: ring.caption
        color: Look.quiet
        font { family: Look.family; pixelSize: Look.captionSize; weight: Font.Medium }
    }
    Rectangle {
        visible: !ring.caption
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Look.inset }
        height: Look.unit; radius: height / 2; color: ring.track
        Rectangle { visible: ring.available; width: parent.width * ring.share; height: parent.height; radius: parent.radius; color: ring.accent }
        Rectangle {
            visible: ring.available
            x: Math.max(0, Math.min(parent.width - width, parent.width * ring.share - width / 2))
            anchors.verticalCenter: parent.verticalCenter
            width: 2 * Look.unit; height: width; radius: width / 2; color: ring.accent
        }
    }
}
