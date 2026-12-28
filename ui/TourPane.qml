pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "."
import "Language.js" as Language
import "Themes.js" as Themes
import "CapabilityStatus.js" as Status

// First use is a guide, not an installer. Pending choices live only in this
// pane; skipping, advancing, or closing does not apply them.
Item {
    id: tour
    objectName: "tourPane"
    required property var panel
    property int step: 0
    property string themeChoice: ""
    property bool compactChoice: false
    readonly property bool canConfigure: !panel.safeMode && !panel.presentationMode && !panel.mirror
    readonly property bool privateTools: !canConfigure || panel.tools?.clipboardPrivate === true
    readonly property var themeOptions: ["klasik", "inci", "gece", "hale"].map(id => Themes.find(id))
    readonly property var steps: [
        { symbol: "spark", title: "Prisma’ya hoş geldin", subtitle: "Günün, araçların ve düzenin tek yerde." },
        { symbol: "appearance", title: "Görünümünü seç", subtitle: "Temayı incele. Uygulamadan önce hiçbir şey değişmez." },
        { symbol: "grid", title: "Gezinme düzenin", subtitle: "Yalnızca adanın sekme görünümünü seç." },
        { symbol: "search", title: "Her şeyi tek yerden bul", subtitle: "Arama ve mevcut kısayollar sana zaman kazandırır." },
        { symbol: "sliders", title: "İsteğe bağlı özellikler", subtitle: "Bu bilgisayardaki mevcut desteği keşfet." },
        { symbol: "check", title: "Hazırsın", subtitle: "Prisma’yı istediğin zaman yeniden düzenleyebilirsin." }
    ]
    readonly property var current: steps[step]
    readonly property var keyRows: {
        const ids = ["command-palette", "clipboard-history", "notes", "snip"]
        const labels = ["Arama", "Pano geçmişi", "Notlar", "Alan yakala ve düzenle"]
        const host = Array.from(desktop.shortcuts?.() ?? [])
        return ids.map((id, index) => {
            const keys = host.find(row => row.id === id)?.keys ?? (id === "command-palette" && !panel.islandOnly && !panel.gameMode ? "Meta+Shift+K" : "")
            return { keys, label: labels[index] }
        }).filter(row => row.keys)
    }
    readonly property var optionalRows: [
        { id: "wallpaper", symbol: "picture", title: "Duvar kâğıdını izle", section: 0,
            state: !Look.wallpaperAvailable ? "unavailable" : Look.get("wallpaperAccent") ? "ready" : "off",
            hint: "İsteğe bağlı vurgu rengi." },
        { id: "agent", symbol: "spark", title: "Yerel ajan önizlemesi (MCP)", section: 3,
            state: Status.agentState(privateTools || panel.agentControl?.blocked === true, panel.agentControl?.supported,
                panel.agentControl?.enabled, panel.agentControl?.status),
            hint: "Yalnızca tema önerisi · Otomatik uygulama yok" },
        { id: "notifications", symbol: "bell", title: "Bildirim geçmişi", section: 7,
            state: Status.noticeState(panel.nativeShell, privateTools, panel.nativeHub?.canListen, panel.nativeHub?.listening, !!panel.alertFeed),
            hint: "İzin ve bağlantı durumu aracıya bağlıdır." }
    ].concat(panel.organizerAvailable && !privateTools ? [
        { id: "organizer", symbol: "grid", title: "Masa grupları", destination: "organizer",
            state: "ready", hint: "Yalnızca başvurular · dosyalar taşınmaz" }
    ] : [])

    function finish() { panel.mode = "" }
    function move(by) {
        if (step + by >= steps.length) finish()
        else { step = Math.max(0, step + by); scroller.contentItem.contentY = 0 }
    }
    function applySelectedTheme() {
        if (!canConfigure) return
        const candidate = themeOptions.find(theme => theme.id === themeChoice)
        if (candidate && candidate.id !== Look.theme.id) panel.applyTheme(candidate)
    }
    function applySelectedLayout() {
        if (canConfigure && compactChoice !== Look.get("compactNavigation"))
            panel.customize("compactNavigation", compactChoice)
    }
    function stateLabel(state) {
        switch (state) {
        case "ready": return Language.text("Hazır")
        case "off": return Language.text("Kapalı")
        case "private": return Language.text("Özel")
        case "unknown": return Language.text("Doğrulanmadı")
        case "preview": return Language.text("Yalnız önizleme")
        case "unsupported": return Language.text("Desteklenmiyor")
        default: return Language.text("Kullanılamıyor")
        }
    }
    function stateTone(state) {
        return state === "ready" ? (Look.light ? "#176b3a" : "#83e6ae")
            : state === "unknown" || state === "unavailable" || state === "preview" ? (Look.light ? "#875109" : "#efc17b") : Look.quiet
    }
    function canOpenOption(row) {
        return canConfigure && ["ready", "off", "unknown", "preview"].includes(row.state)
            && (!row.destination || (row.destination === "organizer" && panel.organizerAvailable))
    }

    focus: true
    Component.onCompleted: {
        themeChoice = Look.theme.id
        compactChoice = Look.get("compactNavigation")
        forceActiveFocus()
    }
    // Native tab focus remains on the actual controls; the guide's root
    // accepts arrows/Enter only when it itself has focus.
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) { finish(); event.accepted = true }
        else if (tour.activeFocus && [Qt.Key_Right, Qt.Key_Left, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) {
            move(event.key === Qt.Key_Left ? -1 : 1)
            event.accepted = true
        }
    }

    component Caption: Text {
        color: Look.quiet
        textFormat: Text.PlainText
        font { family: tour.panel.typeface; pixelSize: Look.captionSize }
        elide: Text.ElideRight
    }
    component Feature: PanelCard {
        id: info
        required property string symbol
        required property string heading
        required property string detail
        Layout.fillWidth: true
        Layout.preferredHeight: row.implicitHeight + 2 * Look.gap
        RowLayout {
            id: row
            anchors.fill: parent
            anchors.margins: Look.gap
            spacing: Look.gap
            IconBadge {
                symbol: info.symbol
                Layout.preferredWidth: 30; Layout.preferredHeight: 30
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    text: info.heading
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Look.ink
                    font { family: tour.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
                }
                Caption {
                    Layout.fillWidth: true
                    text: info.detail
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Look.gap
        RowLayout {
            Layout.fillWidth: true
            spacing: Look.gap
            IconBadge {
                symbol: tour.current.symbol
                Layout.preferredWidth: 38; Layout.preferredHeight: 38
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2
                Text {
                    objectName: "tourTitle"
                    Layout.fillWidth: true
                    text: Language.text(tour.current.title)
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    color: Look.ink
                    font { family: tour.panel.typeface; pixelSize: Look.headingSize; weight: Font.DemiBold }
                }
                Caption {
                    Layout.fillWidth: true
                    text: Language.text(tour.current.subtitle)
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                }
            }
            PanelButton {
                objectName: "tourSkip"
                text: Language.text("Geç")
                Layout.preferredHeight: 30
                onClicked: tour.finish()
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: Look.unit
            Repeater {
                model: tour.steps.length
                Rectangle {
                    required property int index
                    Layout.fillWidth: true
                    Layout.preferredHeight: 3
                    radius: 1.5
                    color: index <= tour.step ? tour.panel.accent : Look.chip
                }
            }
        }
        ScrollView {
            id: scroller
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: availableWidth
            contentHeight: body.implicitHeight
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical.policy: ScrollBar.AsNeeded
            ColumnLayout {
                id: body
                width: scroller.availableWidth
                spacing: Look.gap
                Loader {
                    Layout.fillWidth: true
                    sourceComponent: [welcome, themes, navigation, shortcuts, optional, ready][tour.step]
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: Look.gap
            PanelButton {
                objectName: "tourBack"
                Layout.preferredWidth: 84
                Layout.preferredHeight: 34
                enabled: tour.step > 0
                text: Language.text("Geri")
                onClicked: tour.move(-1)
            }
            Caption {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                Accessible.name: Language.text("Adım") + " " + (tour.step + 1) + "/" + tour.steps.length
                text: (tour.step + 1) + " / " + tour.steps.length
            }
            PanelButton {
                objectName: "tourNext"
                Layout.preferredWidth: 84
                Layout.preferredHeight: 34
                selected: true
                text: tour.step === tour.steps.length - 1 ? Language.text("Başla") : Language.text("İleri")
                onClicked: tour.move(1)
            }
        }
    }

    Component {
        id: welcome
        ColumnLayout {
            spacing: Look.gap
            Feature {
                symbol: "grid"; heading: Language.text("Üst ada")
                detail: Language.text("Müzik, bildirimler, günlük görünüm ve denetimler.")
            }
            Feature {
                symbol: "search"; heading: Language.text("Arama")
                detail: Language.text(tour.panel.islandOnly ? "Ada içindeki sekmelerden araçlarına ulaş."
                    : "Uygulama, hesap ve yerel eylemleri bir menüde bul.")
            }
            Feature {
                symbol: "appearance"; heading: Language.text("Kendi düzenin")
                detail: Language.text(tour.panel.islandOnly ? "Sistemin Dock'u korunuyor."
                    : "Prisma'nın kendi barı; sistem kabuğu değiştirilmez.")
            }
        }
    }

    Component {
        id: themes
        ColumnLayout {
            spacing: Look.gap
            GridLayout {
                Layout.fillWidth: true
                columns: width >= 340 ? 4 : 2
                columnSpacing: Look.gap; rowSpacing: Look.gap
                uniformCellWidths: true
                Repeater {
                    model: tour.themeOptions
                    Button {
                        id: tile
                        required property var modelData
                        readonly property bool chosen: tour.themeChoice === modelData.id
                        objectName: "tourTheme-" + modelData.id
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.preferredHeight: 88
                        padding: 2
                        hoverEnabled: true
                        enabled: tour.canConfigure
                        Accessible.name: Language.text(modelData.name)
                        Accessible.checkable: true
                        Accessible.checked: chosen
                        onClicked: tour.themeChoice = modelData.id
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        background: Rectangle {
                            radius: 9
                            color: tile.modelData.ground
                            border.width: tile.chosen || tile.visualFocus ? 2 : 1
                            border.color: tile.visualFocus ? Look.foregroundFor(color)
                                : tile.chosen ? tour.panel.accent : Qt.alpha(Look.foregroundFor(color), .25)
                        }
                        contentItem: ThemePreview {
                            theme: tile.modelData
                            previewPrefix: "tourThemePreview"
                            chosen: tile.chosen
                            selectionColor: tour.panel.accent
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Caption {
                    Layout.fillWidth: true
                    text: Language.text("Mevcut tema") + ": " + Language.text(Look.theme.name)
                    wrapMode: Text.WordWrap
                }
                PanelButton {
                    objectName: "tourThemeApply"
                    Layout.preferredHeight: Look.controlHeight
                    text: Language.text("Temayı uygula")
                    selected: true
                    enabled: tour.canConfigure && tour.themeChoice !== Look.theme.id
                        && tour.themeOptions.some(theme => theme.id === tour.themeChoice)
                    onClicked: tour.applySelectedTheme()
                }
            }
            Caption {
                Layout.fillWidth: true
                text: Language.text("Daha fazla tema ve renk Ayarlar’da.")
                wrapMode: Text.WordWrap
            }
        }
    }

    Component {
        id: navigation
        ColumnLayout {
            spacing: Look.gap
            RowLayout {
                Layout.fillWidth: true
                spacing: Look.gap
                Repeater {
                    model: [{ compact: false, id: "theme", title: "Tema düzeni", hint: "Temanın kendi sekmeleri" },
                        { compact: true, id: "compact", title: "Kompakt kapsül", hint: "İlk sekmeler ve açık sayfa" }]
                    Button {
                        id: option
                        required property var modelData
                        readonly property bool chosen: tour.compactChoice === modelData.compact
                        objectName: "tourLayout-" + modelData.id
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.preferredHeight: 106
                        enabled: tour.canConfigure
                        padding: 6
                        hoverEnabled: true
                        Accessible.name: Language.text(modelData.title)
                        Accessible.checkable: true
                        Accessible.checked: chosen
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        onClicked: tour.compactChoice = modelData.compact
                        background: PanelCard {
                            lit: option.chosen
                            focused: option.chosen || option.visualFocus
                            hovered: option.hovered
                            accent: tour.panel.accent
                        }
                        contentItem: ColumnLayout {
                            spacing: 4
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 35
                                color: Look.ground
                                radius: Look.controlRadius
                                Rectangle {
                                    anchors.centerIn: parent
                                    height: 23
                                    width: navRow.implicitWidth + 8
                                    color: option.modelData.compact ? Look.raised : "transparent"
                                    radius: height / 2
                                    Row {
                                        id: navRow
                                        anchors.centerIn: parent
                                        spacing: 3
                                        Repeater {
                                            model: option.modelData.compact ? ["music","grid","dots","gear"]
                                                : ["music","bell","folder","grid","sliders","calendar","gear"]
                                            Item {
                                                required property string modelData
                                                required property int index
                                                width: 12; height: 14
                                                Rectangle {
                                                    anchors.fill: parent
                                                    visible: parent.index === 0
                                                    radius: 3
                                                    color: tour.panel.accent
                                                }
                                                SymbolIcon {
                                                    anchors.centerIn: parent
                                                    name: parent.modelData
                                                    width: 10; height: 10
                                                    ink: parent.index === 0 ? Look.foregroundFor(tour.panel.accent) : Look.ink
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: Language.text(option.modelData.title)
                                textFormat: Text.PlainText
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                color: Look.ink
                                font { family: tour.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
                            }
                            Caption {
                                Layout.fillWidth: true
                                text: Language.text(option.modelData.hint)
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Caption {
                    Layout.fillWidth: true
                    text: Language.text("Mevcut düzen") + ": " + Language.text(Look.get("compactNavigation") ? "Kompakt kapsül" : "Tema düzeni")
                    wrapMode: Text.WordWrap
                }
                PanelButton {
                    objectName: "tourLayoutApply"
                    Layout.preferredHeight: Look.controlHeight
                    text: Language.text("Düzeni uygula")
                    selected: true
                    enabled: tour.canConfigure && tour.compactChoice !== Look.get("compactNavigation")
                    onClicked: tour.applySelectedLayout()
                }
            }
            Caption {
                Layout.fillWidth: true
                text: Language.text("Bu seçim masaüstünü veya sistem barını değiştirmez.")
                wrapMode: Text.WordWrap
            }
        }
    }

    Component {
        id: shortcuts
        ColumnLayout {
            spacing: Look.gap
            Feature {
                symbol: "search"; heading: Language.text("Arama")
                detail: Language.text(tour.panel.islandOnly ? "Ada içindeki sekmelerden araçlarına ulaş."
                    : "“20 dk sonra su iç” veya basit bir hesap yazmayı dene.")
            }
            Repeater {
                model: tour.keyRows
                RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Look.gap
                    Rectangle {
                        Layout.preferredWidth: 128
                        Layout.preferredHeight: Look.controlHeight
                        radius: Look.smallRadius
                        color: Look.card
                        Text {
                            anchors.fill: parent
                            anchors.margins: 3
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            text: modelData.keys
                            color: Look.ink
                            font { family: tour.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: Language.text(modelData.label)
                        color: Look.ink
                        elide: Text.ElideRight
                        font { family: tour.panel.typeface; pixelSize: Look.bodySize }
                    }
                }
            }
        }
    }

    Component {
        id: optional
        ColumnLayout {
            spacing: Look.gap
            Repeater {
                model: tour.optionalRows
                PanelCard {
                    id: optionalCard
                    required property var modelData
                    readonly property string stateCode: modelData.state
                    objectName: "tourOption-" + modelData.id
                    Layout.fillWidth: true
                    Layout.preferredHeight: optionRow.implicitHeight + 2 * Look.gap
                    RowLayout {
                        id: optionRow
                        anchors.fill: parent
                        anchors.margins: Look.gap
                        spacing: Look.gap
                        SymbolIcon {
                            Layout.preferredWidth: 18; Layout.preferredHeight: 18
                            name: optionalCard.modelData.symbol
                            ink: tour.panel.accent
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: 1
                            Text {
                                Layout.fillWidth: true
                                text: Language.text(optionalCard.modelData.title)
                                color: Look.ink
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font { family: tour.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
                            }
                            Caption {
                                Layout.fillWidth: true
                                text: Language.text(optionalCard.modelData.hint)
                                elide: Text.ElideRight
                            }
                        }
                        Caption {
                            text: tour.stateLabel(optionalCard.stateCode)
                            color: tour.stateTone(optionalCard.stateCode)
                        }
                        PanelButton {
                            objectName: "tourOptionLink-" + optionalCard.modelData.id
                            visible: tour.canOpenOption(optionalCard.modelData)
                            iconOnly: true
                            symbol: optionalCard.modelData.destination ? "forward" : "gear"
                            text: Language.text(optionalCard.modelData.destination ? "Aç" : "Ayarlar")
                            Layout.preferredWidth: 28; Layout.preferredHeight: 28
                            Accessible.name: Language.text(optionalCard.modelData.title) + " · " + text
                            onClicked: if (tour.canOpenOption(optionalCard.modelData)) {
                                if (optionalCard.modelData.destination === "organizer") tour.panel.toggle("organizer", true)
                                else tour.panel.openSettings(optionalCard.modelData.section)
                            }
                        }
                    }
                }
            }
            Caption {
                Layout.fillWidth: true
                text: Language.text("Hiçbir izin kendiliğinden açılmaz; Ayarlar’dan seçebilirsin.")
                wrapMode: Text.WordWrap
            }
        }
    }

    Component {
        id: ready
        ColumnLayout {
            spacing: Look.gap
            Feature {
                symbol: "appearance"; heading: Language.text("Mevcut tema")
                detail: Language.text(Look.theme.name)
            }
            Feature {
                symbol: "grid"; heading: Language.text("Mevcut düzen")
                detail: Language.text(Look.get("compactNavigation") ? "Kompakt kapsül" : "Tema düzeni")
            }
            Feature {
                symbol: "sliders"; heading: Language.text("Ayarlar")
                detail: Language.text("İstediğin zaman görünümü ve özellikleri yeniden düzenle.")
            }
        }
    }
}
