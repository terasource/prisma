pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

// What is playing. The island behind it takes the colours of the cover.
Item {
    id: activity
    required property var panel
    readonly property var media: panel.session.media ?? ({})
    readonly property bool present: media.available === true
    readonly property real duration: media.duration ?? 0
    readonly property real position: {
        const reported = media.position ?? -1
        if (reported < 0)
            return -1
        const sinceSample = media.playing && media.sampledAt
            ? Math.max(0, panel.clock.getTime() - media.sampledAt) * (media.rate ?? 1) : 0
        return duration > 0 ? Math.min(duration, reported + sinceSample) : reported + sinceSample
    }
    function formatPosition(milliseconds) {
        const seconds = Math.floor(milliseconds / 1000)
        return Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0")
    }

    component Transport: Button {
        id: transport
        property string symbol
        property real size: 25
        padding: 0
        implicitWidth: size + 16
        implicitHeight: size + 16
        hoverEnabled: true
        opacity: enabled ? 1 : 0.35
        Accessible.name: text
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle { radius: Look.round(width / 2); color: transport.hovered ? "#26ffffff" : "transparent"; border.width: transport.visualFocus ? 1.5 : 0; border.color: "#ffffff" }
        contentItem: Item {
            SymbolIcon {
                anchors.centerIn: parent
                width: transport.size; height: width
                scale: transport.down ? 0.88 : 1
                name: transport.symbol
                ink: "#ffffff"
            }
        }
    }

    EmptyState {
        anchors.centerIn: parent
        visible: !activity.present
        symbol: "music"
        title: Language.text("Şu an bir şey çalmıyor")
        hint: Language.text("Bir uygulamada oynatmayı başlat")
    }

    Item {
        anchors.fill: parent
        visible: activity.present
        PanelButton {
            objectName: "lyricsToggle"
            z: 2
            anchors { right: parent.right; top: parent.top; topMargin: -8; rightMargin: 24 }
            width: 28; height: 28
            iconOnly: true
            iconSize: 15
            symbol: "text"
            visible: !!activity.panel.lyrics && activity.panel.song
            opacity: activity.panel.lyricsShown ? 1 : 0.55
            text: activity.panel.lyricsShown ? Language.text("Sözleri gizle") : Language.text("Sözleri göster")
            onClicked: activity.panel.lyricsShown = !activity.panel.lyricsShown
        }
        LyricsView {
            anchors { left: parent.left; right: parent.right; top: volume.bottom; bottom: parent.bottom; topMargin: 8 }
            visible: activity.panel.lyricsShown && activity.panel.song && !!activity.panel.lyrics && height > 40
            panel: activity.panel
        }
        PanelButton {
            objectName: "coverBackdropToggle"
            z: 2
            anchors { right: parent.right; top: parent.top; topMargin: -8; rightMargin: -6 }
            width: 28; height: 28
            iconOnly: true
            iconSize: 15
            symbol: "appearance"
            opacity: activity.panel.coverBackdrop ? 1 : 0.55
            text: activity.panel.coverBackdrop ? Language.text("Kapak renklerini kapat") : Language.text("Kapak renklerini aç")
            onClicked: activity.panel.coverBackdrop = !activity.panel.coverBackdrop
        }
        Item {
            id: art
            x: 10; y: 6
            width: 88; height: 88
            Image {
                id: cover
                anchors.fill: parent
                source: activity.panel.cover?.image?.toString() || (activity.media.artwork ?? "")
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(264, 264)
                visible: status === Image.Ready
            }
            CoverStandIn { objectName: "coverStandIn"; anchors.fill: parent; visible: !cover.visible; media: activity.media }
            Rectangle {
                anchors { right: parent.right; bottom: parent.bottom; rightMargin: -9; bottomMargin: -8 }
                width: 30; height: 30
                radius: Look.corner(10)
                visible: source.known
                color: "#101012"
                AppBadge {
                    id: source
                    anchors.centerIn: parent
                    width: 22; height: 22
                    brand: activity.media.brand ?? ""
                    app: activity.media.app ?? ""
                }
            }
        }
        Column {
            anchors { left: art.right; leftMargin: 24; right: transports.left; rightMargin: 8; verticalCenter: art.verticalCenter }
            spacing: 3
            Text {
                objectName: "mediaTitle"
                width: parent.width
                text: activity.media.title || activity.media.player || Language.text("Medya")
                textFormat: Text.PlainText
                elide: Text.ElideRight
                maximumLineCount: 1
                color: "#ffffff"
                font { family: activity.panel.typeface; pixelSize: Look.type(17); weight: Look.heavy; letterSpacing: -0.2 }
            }
            Text {
                width: parent.width
                text: activity.media.artist || activity.media.album || activity.panel.mediaSource || Language.text("Bağlı oynatıcı")
                textFormat: Text.PlainText
                elide: Text.ElideRight
                maximumLineCount: 1
                color: Look.soft
                font { family: activity.panel.typeface; pixelSize: Look.type(13); weight: Font.Medium }
            }
        }
        Row {
            id: transports
            anchors { right: parent.right; rightMargin: 2; verticalCenter: art.verticalCenter }
            spacing: Look.unit
            Transport {
                anchors.verticalCenter: parent.verticalCenter
                enabled: activity.media.previous === true
                text: Language.text("Önceki parça")
                symbol: "rewind"
                onClicked: activity.panel.session.mediaCommand("Previous")
            }
            Transport {
                objectName: "mediaToggle"
                anchors.verticalCenter: parent.verticalCenter
                size: 32
                enabled: activity.media.playing ? activity.media.pausable === true : activity.media.playable === true
                text: activity.media.playing ? Language.text("Duraklat") : Language.text("Oynat")
                symbol: activity.media.playing ? "pause-filled" : "play-filled"
                onClicked: activity.panel.session.mediaCommand("PlayPause")
            }
            Transport {
                anchors.verticalCenter: parent.verticalCenter
                enabled: activity.media.next === true
                text: Language.text("Sonraki parça")
                symbol: "fast-forward"
                onClicked: activity.panel.session.mediaCommand("Next")
            }
        }
        PanelSlider {
            id: seek
            objectName: "mediaSeek"
            waveform: true
            playing: activity.media.playing === true
            anchors { left: parent.left; right: parent.right; top: art.bottom; topMargin: 17; leftMargin: 2; rightMargin: 2 }
            height: 18
            visible: activity.position >= 0 && activity.duration > 0
            enabled: activity.media.canSeek === true
            showsWhenDisabled: true
            accent: Look.light ? Look.bright : "#f0efea"
            from: 0; to: Math.max(1, activity.duration); follows: Math.max(0, activity.position)
            live: false
            Accessible.name: Language.text("Oynatma konumu")
            onChosen: target => activity.panel.session.seekMedia(target)
        }
        component Clock: Text {
            color: Look.soft
            font { family: activity.panel.typeface; pixelSize: Look.bodySize; weight: Font.Medium; features: ({ "tnum": 1 }) }
        }
        Clock {
            objectName: "mediaElapsed"
            anchors { left: parent.left; leftMargin: 4; verticalCenter: volume.verticalCenter }
            visible: activity.position >= 0
            text: activity.formatPosition(Math.max(0, activity.position))
        }
        Clock {
            objectName: "mediaDuration"
            anchors { right: parent.right; rightMargin: 4; verticalCenter: volume.verticalCenter }
            visible: activity.duration > 0
            text: "-" + activity.formatPosition(Math.max(0, activity.duration - Math.max(0, activity.position)))
        }
        Row {
            id: volume
            anchors { horizontalCenter: parent.horizontalCenter; top: seek.bottom; topMargin: 3 }
            spacing: 9
            visible: activity.panel.session.audioReady === true
            SymbolIcon { anchors.verticalCenter: parent.verticalCenter; width: 15; height: 15; name: activity.panel.session.muted ? "muted" : "volume"; ink: "#f0efea" }
            PanelSlider {
                objectName: "mediaVolume"
                width: 108; height: 22
                slim: true
                accent: Look.light ? Look.bright : "#f0efea"
                from: 0; to: 100; stepSize: 1
                Accessible.name: Language.text("Ses")
                Binding on value { when: !parent.pressed; value: activity.panel.session.volume ?? 0; restoreMode: Binding.RestoreNone }
                onMoved: activity.panel.session.setVolume(Math.round(value))
            }
        }
    }
}
