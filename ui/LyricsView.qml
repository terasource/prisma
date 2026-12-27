pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language

// The words of the song. The line being sung is white and stays in the middle; a click goes to a line.
Item {
    id: view
    required property var panel
    property color ink: Look.ink
    property color mutedInk: Look.soft
    readonly property var lines: panel.lyricLines
    readonly property bool timed: panel.lyricsTimed
    readonly property string status: panel.lyrics?.state ?? ""
    clip: true

    Text {
        objectName: "lyricsStatus"
        anchors.centerIn: parent
        width: parent.width - 40
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        visible: list.count === 0
        text: view.status === "loading" ? Language.text("Sözler aranıyor…") : view.status === "offline" ? Language.text("Söz servisine ulaşılamadı.")
            : view.status === "none" ? Language.text("Bu şarkının sözleri bulunamadı.") : ""
        color: view.mutedInk
        font { family: view.panel.typeface; pixelSize: Look.type(13); weight: Font.Medium }
    }
    ListView {
        id: list
        objectName: "lyricsList"
        anchors.fill: parent
        model: view.lines
        spacing: 9
        boundsBehavior: Flickable.StopAtBounds
        // Left alone while someone reads elsewhere in the song.
        property bool reading: false
        onMovementStarted: { reading = true; back.restart() }
        WheelHandler { acceptedDevices: PointerDevice.Mouse; onWheel: event => { list.reading = true; back.restart(); event.accepted = false } }
        Timer { id: back; interval: 4000; onTriggered: { list.reading = false; list.follow() } }
        function follow() {
            if (reading || !view.timed || view.panel.lyricIndex < 0) return
            const from = contentY
            positionViewAtIndex(view.panel.lyricIndex, ListView.Center)
            const to = contentY
            if (view.panel.motionDisabled || Math.abs(to - from) > height * 2) return
            contentY = from
            glide.from = from; glide.to = to
            glide.restart()
        }
        NumberAnimation { id: glide; target: list; property: "contentY"; duration: Look.time(320); easing.type: Easing.OutCubic }
        Connections { target: view.panel; function onLyricIndexChanged() { list.follow() } }
        onCountChanged: { reading = false; Qt.callLater(follow) }
        delegate: Text {
            id: line
            required property var modelData
            required property int index
            readonly property bool current: view.timed && index === view.panel.lyricIndex
            objectName: "lyric" + index
            width: list.width - 24
            x: 12
            text: modelData.text || "♪"
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
            color: !view.timed || current ? view.ink : view.mutedInk
            scale: current ? 1 : 0.9
            font { family: view.panel.typeface; pixelSize: Look.type(17); weight: Look.heavy; letterSpacing: -0.2 }
            Behavior on scale { enabled: !view.panel.motionDisabled; NumberAnimation { duration: Look.time(220); easing.type: Easing.OutCubic } }
            Behavior on color { enabled: !view.panel.motionDisabled; ColorAnimation { duration: Look.time(220) } }
            TapHandler { enabled: view.timed && view.panel.session.media?.canSeek === true; onTapped: { list.reading = false; view.panel.session.seekMedia(line.modelData.at) } }
            HoverHandler { enabled: view.timed && view.panel.session.media?.canSeek === true; cursorShape: Qt.PointingHandCursor }
        }
    }
}
