pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

// The compact player keeps the cover, metadata and transport together.
// A cover-lit page is deliberately dark; switching it off restores the theme.
Item {
    id: activity
    objectName: "mediaPlayerPane"
    required property var panel
    readonly property var media: panel.session.media ?? ({})
    readonly property bool present: media.available === true
    readonly property var sources: !panel.presentationMode ? Array.from(panel.session.mediaSources ?? []) : []
    readonly property string selectedSource: String(panel.session.selectedMediaSource ?? "")
    readonly property bool sourceChoice: panel.mediaSourceChoice === true
    readonly property bool missingSource: sourceChoice && !!selectedSource && !sources.some(row => row.id === selectedSource)
    readonly property real playerRoom: height - (sourceChoice ? 34 : 0)
    readonly property bool coverLit: panel.coverBackdrop && present
    readonly property color primaryInk: coverLit ? "#f5f5f7" : Look.ink
    readonly property color secondaryInk: coverLit ? "#d7dae3" : Look.soft
    readonly property color progressInk: coverLit ? "#f0efea" : panel.accent
    readonly property bool showLyrics: panel.lyricsShown && panel.song && !!panel.lyrics
    readonly property bool compact: width < 296 || (!showLyrics && playerRoom < 156)
    readonly property int coverSize: Math.min(compact ? 72 : 88, Math.max(56, Math.floor(width * 0.24 / Look.unit) * Look.unit))
    readonly property real duration: Number.isFinite(media.duration) ? Math.max(0, media.duration) : 0
    readonly property real position: {
        const reported = media.position ?? -1
        if (!Number.isFinite(reported) || reported < 0) return -1
        const rate = Number.isFinite(media.rate) ? Math.max(0, media.rate) : 1
        const sinceSample = media.playing && Number.isFinite(media.sampledAt) && media.sampledAt > 0
            ? Math.max(0, panel.clock.getTime() - media.sampledAt) * rate : 0
        return duration > 0 ? Math.min(duration, reported + sinceSample) : reported + sinceSample
    }
    readonly property bool positionKnown: position >= 0
    readonly property bool hasTimeline: positionKnown && duration > 0

    function command(action) {
        if (panel.presentationMode || !present) return
        if (typeof panel.session.mediaCommandFor === "function")
            panel.session.mediaCommandFor(String(media.sourceId ?? ""), action)
        else panel.session.mediaCommand(action)
    }
    function oneLine(text) {
        return String(text ?? "").replace(/\s+/g, " ").trim()
    }
    function formatPosition(milliseconds) {
        const seconds = Math.floor(Math.max(0, milliseconds) / 1000)
        return seconds >= 3600 ? Math.floor(seconds / 3600) + ":" + String(Math.floor(seconds / 60) % 60).padStart(2, "0") + ":" + String(seconds % 60).padStart(2, "0")
            : Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0")
    }

    component Transport: Button {
        id: transport
        property string symbol
        property bool primary: false
        property bool selected: false
        property int targetSize: activity.compact ? 28 : 36
        property int iconSize: activity.compact ? 16 : 20
        padding: 0
        implicitWidth: targetSize
        implicitHeight: targetSize
        hoverEnabled: true
        opacity: enabled ? 1 : 0.42
        Accessible.name: text
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle {
            radius: transport.primary ? Look.corner(Math.min(width, height) / 2) : Look.controlRadius
            color: transport.primary ? (transport.down ? Qt.darker(activity.progressInk, 1.12) : activity.progressInk)
                : transport.down || transport.selected ? Qt.alpha(activity.primaryInk, 0.16)
                : transport.hovered ? Qt.alpha(activity.primaryInk, 0.10) : "transparent"
            border.width: transport.visualFocus ? 2 : 0
            border.color: transport.primary ? activity.primaryInk : activity.progressInk
            Behavior on color { ColorAnimation { duration: Look.time(120) } }
        }
        contentItem: Item {
            SymbolIcon {
                anchors.centerIn: parent
                width: transport.iconSize; height: width
                scale: transport.down ? 0.90 : 1
                name: transport.symbol
                ink: transport.primary ? Look.foregroundFor(transport.background.color) : activity.primaryInk
            }
        }
        PanelToolTip { parent: transport; text: transport.text; visible: transport.hovered && !transport.down }
    }

    EmptyState {
        anchors.centerIn: parent
        visible: !activity.present
        symbol: "music"
        title: Language.text(activity.missingSource ? "Seçili oynatıcı ayrıldı" : "Şu an bir şey çalmıyor")
        hint: Language.text(activity.missingSource ? "Otomatik veya başka bir kaynak seç" : "Bir uygulamada oynatmayı başlat")
    }

    RowLayout {
        id: sourceLine
        objectName: "mediaSourceLine"
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 28
        visible: activity.sourceChoice
        spacing: Look.unit
        SymbolIcon { name: "music"; ink: activity.secondaryInk; Layout.preferredWidth: 15; Layout.preferredHeight: 15 }
        PanelComboBox {
            id: sourcePicker
            objectName: "mediaSourcePicker"
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            darkBackdrop: activity.coverLit
            ink: activity.primaryInk
            accent: activity.progressInk
            model: [{id: "", label: Language.text("Otomatik kaynak")}].concat(activity.sources)
            textRole: "label"; valueRole: "id"
            currentIndex: activity.missingSource ? -1 : activity.selectedSource ? activity.sources.findIndex(row => row.id === activity.selectedSource) + 1 : 0
            displayText: activity.missingSource ? Language.text("Seçili oynatıcı ayrıldı") : currentText
            Accessible.name: Language.text("Medya kaynağı")
            onActivated: index => {
                const chosen = sourcePicker.model[index]
                if (chosen && !activity.panel.presentationMode)
                    activity.panel.session.selectMediaSource(chosen.id)
            }
        }
    }
    ColumnLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        anchors.topMargin: activity.sourceChoice ? 34 : 0
        height: activity.showLyrics ? activity.playerRoom : implicitHeight
        visible: activity.present
        spacing: activity.compact ? Look.unit : Look.gap

        RowLayout {
            Layout.fillWidth: true
            spacing: Look.inset
            Item {
                id: art
                objectName: "mediaArt"
                Layout.preferredWidth: activity.coverSize
                Layout.preferredHeight: activity.coverSize
                Layout.alignment: Qt.AlignTop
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
                    anchors { right: parent.right; bottom: parent.bottom; margins: Look.unit }
                    width: activity.compact ? 20 : 24; height: width
                    radius: Look.corner(8)
                    visible: source.known
                    color: "#101012"
                    AppBadge {
                        id: source
                        anchors.centerIn: parent
                        width: parent.width - 4; height: width
                        brand: activity.media.brand ?? ""
                        app: activity.media.app ?? ""
                    }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Look.unit
                Text {
                    id: title
                    objectName: "mediaTitle"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: activity.oneLine(activity.media.title || activity.media.player || Language.text("Medya"))
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: activity.primaryInk
                    font { family: activity.panel.typeface; pixelSize: Look.type(activity.compact ? 15 : 18); weight: Font.DemiBold; letterSpacing: -0.2 }
                    HoverHandler { id: titleHover }
                    PanelToolTip { parent: title; text: title.text; visible: titleHover.hovered && title.truncated }
                }
                Text {
                    objectName: "mediaArtist"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: activity.oneLine(activity.media.artist || activity.media.album || activity.panel.mediaSource || Language.text("Bağlı oynatıcı"))
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: activity.secondaryInk
                    font { family: activity.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium }
                }
                RowLayout {
                    objectName: "mediaTransportRow"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: activity.compact ? 2 : Look.unit
                    Transport {
                        objectName: "mediaPrevious"
                        enabled: activity.media.previous === true
                        text: Language.text("Önceki parça")
                        symbol: "rewind"
                        onClicked: activity.command("Previous")
                    }
                    Transport {
                        objectName: "mediaToggle"
                        primary: true
                        targetSize: activity.compact ? 32 : 40
                        iconSize: activity.compact ? 20 : 25
                        enabled: activity.media.playing ? activity.media.pausable === true : activity.media.playable === true
                        text: activity.media.playing ? Language.text("Duraklat") : Language.text("Oynat")
                        symbol: activity.media.playing ? "pause-filled" : "play-filled"
                        onClicked: activity.command("PlayPause")
                    }
                    Transport {
                        objectName: "mediaNext"
                        enabled: activity.media.next === true
                        text: Language.text("Sonraki parça")
                        symbol: "fast-forward"
                        onClicked: activity.command("Next")
                    }
                    Item { Layout.fillWidth: true; Layout.minimumWidth: 0 }
                    Transport {
                        objectName: "lyricsToggle"
                        targetSize: 28
                        iconSize: 15
                        visible: !!activity.panel.lyrics && activity.panel.song
                        selected: activity.panel.lyricsShown
                        text: selected ? Language.text("Sözleri gizle") : Language.text("Sözleri göster")
                        symbol: "text"
                        onClicked: activity.panel.lyricsShown = !activity.panel.lyricsShown
                    }
                    Transport {
                        objectName: "coverBackdropToggle"
                        targetSize: 28
                        iconSize: 15
                        selected: activity.panel.coverBackdrop
                        text: selected ? Language.text("Kapak renklerini kapat") : Language.text("Kapak renklerini aç")
                        symbol: "appearance"
                        onClicked: activity.panel.coverBackdrop = !activity.panel.coverBackdrop
                    }
                }
            }
        }

        component Clock: Text {
            color: activity.secondaryInk
            font { family: activity.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium; features: ({ "tnum": 1 }) }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: activity.compact ? 20 : 24
            spacing: Look.gap
            Clock {
                objectName: "mediaElapsed"
                visible: activity.positionKnown
                text: activity.formatPosition(activity.position)
            }
            MediaSeekSlider {
                objectName: "mediaSeek"
                session: activity.panel.session
                interactionAllowed: !activity.panel.presentationMode
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredHeight: 20
                waveform: true
                playing: activity.media.playing === true
                visible: activity.hasTimeline
                enabled: seekReady
                showsWhenDisabled: true
                ink: activity.primaryInk
                accent: activity.progressInk
                from: 0; to: Math.max(1, activity.duration); follows: Math.max(0, activity.position)
                live: false
                Accessible.name: Language.text("Oynatma konumu")
            }
            Clock {
                Layout.fillWidth: true
                visible: !activity.hasTimeline
                horizontalAlignment: Text.AlignHCenter
                text: Language.text(activity.positionKnown ? "Süre bilinmiyor" : "Konum bilinmiyor")
                elide: Text.ElideRight
            }
            Clock {
                objectName: "mediaDuration"
                visible: activity.duration > 0
                // Without a known position, only show the reported total duration.
                text: activity.positionKnown ? "-" + activity.formatPosition(activity.duration - activity.position) : activity.formatPosition(activity.duration)
            }
        }
        RowLayout {
            objectName: "mediaVolumeRow"
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            visible: activity.panel.session.audioReady === true
            spacing: Look.gap
            Item { Layout.fillWidth: true; Layout.minimumWidth: 0 }
            Transport {
                objectName: "mediaMute"
                targetSize: 28; iconSize: 15
                symbol: activity.panel.session.muted ? "muted" : "volume"
                text: activity.panel.session.muted ? Language.text("Sesi aç") : Language.text("Sesi kapat")
                selected: activity.panel.session.muted === true
                onClicked: activity.panel.session.toggleMute()
            }
            PanelSlider {
                objectName: "mediaVolume"
                Layout.fillWidth: true
                Layout.minimumWidth: 24
                Layout.preferredWidth: 132
                Layout.maximumWidth: 176
                Layout.preferredHeight: 24
                slim: true
                ink: activity.primaryInk
                trackTone: Qt.alpha(activity.primaryInk, 0.22)
                accent: activity.progressInk
                from: 0; to: 100; stepSize: 1
                follows: activity.panel.session.volume ?? 0
                Accessible.name: Language.text("Ses")
                onMoved: activity.panel.session.setVolume(Math.round(value))
            }
            Clock { objectName: "mediaVolumeValue"; text: Math.round(activity.panel.session.volume ?? 0) + "%" }
            Item { Layout.fillWidth: true; Layout.minimumWidth: 0 }
        }
        LyricsView {
            id: words
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: activity.showLyrics
            panel: activity.panel
            ink: activity.primaryInk
            mutedInk: activity.secondaryInk
        }
    }
}
