import QtQuick
import "Language.js" as Language
import "Tones.js" as Tones
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

ColumnLayout {
    id: appearance
    required property var panel
    spacing: 8
    property var trial: null
    property int section: 0
    property bool naming: false
    // The many sliders stay folded until they are wanted.
    property bool fine: false
    onSectionChanged: scroller.contentItem.contentY = 0
    // While something is looked for, the matching lines of every section are listed together.
    readonly property string query: plain(finder.text)
    onQueryChanged: scroller.contentItem.contentY = 0
    function plain(text) { return String(text ?? "").trim().toLowerCase().replace(/ı/g, "i").normalize("NFD").replace(/[\u0300-\u036f]/g, "") }
    function fits(text) { const words = plain(text); return query === "" || query.split(/\s+/).every(word => words.includes(word)) }
    function shows(index) { return query !== "" || section === index }
    readonly property var speech: panel.dictation
    readonly property var keys: Array.from(desktop.shortcuts?.() ?? [])
    function keyText(id) {
        const known = keys.find(entry => entry.id === id)?.keys ?? ""
        return known.replace("Space", Language.text("Boşluk"))
    }
    Component.onCompleted: {
        section = panel.settingsSection // Asked for by whoever opened the page, once.
        panel.settingsSection = 0
        if (!panel.pendingAppearanceTrial || panel.safeMode) return
        trial = Object.assign({}, panel.glassPreferences, panel.pendingAppearanceTrial)
        panel.pendingAppearanceTrial = null
    }
    function considerBackup(file) {
        const found = panel.backup.inspect(file)
        backups.chosen = found.valid ? file : ""
        backups.message = found.valid ? Language.text("%1 tarihli yedek: %2 not, %3 profil. Şimdiki ayarların önce ayrıca yedeklenir.")
            .arg(Language.locale().toString(new Date(found.created), "d MMMM yyyy HH:mm")).arg(found.notes).arg(found.profiles)
            : Language.text("Bu dosya bir Prizma yedeği değil.")
    }
    function trialPreset(values) {
        return panel.presets.find(entry => entry.id === values.preset) ?? panel.appearance
    }

    function trialMaterial(values) {
        return {
            transparency: values.glassTransparency / 100,
            shadow: values.shadowStrength / 65,
            rimWidth: values.rimThickness * 0.018,
            rimOpacity: 1 - values.rimTransparency / 100,
            rimColor: panel.rimColors[values.rimColor].tone
        }
    }
    function updateGlass(key, value) {
        if (!trial) {
            panel.setGlassPreference(key, value)
            return
        }
        const changed = Object.assign({}, trial)
        changed[key] = value
        trial = changed
    }

    SectionHeading {
        panel: appearance.panel
        title: Language.text("Ayarlar")
        Layout.fillWidth: true
        PanelTextField {
            id: finder
            objectName: "settingsFinder"
            Layout.preferredWidth: appearance.width < 420 ? 110 : 170
            Layout.preferredHeight: 28
            enabled: !appearance.trial
            placeholderText: Language.text("Ayarlarda ara")
            Accessible.name: placeholderText
            Keys.onEscapePressed: event => { if (text) clear(); else event.accepted = false }
        }
        PanelButton {
            objectName: "appearancePreviewButton"
            visible: appearance.section === 0 && appearance.query === ""
            text: Language.text("Dene")
            enabled: !appearance.trial && !appearance.panel.safeMode
            accent: appearance.panel.accent
            Layout.preferredHeight: 27
            onClicked: appearance.trial = Object.assign({}, appearance.panel.glassPreferences)
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 16
        ColumnLayout {
            id: side
            readonly property bool tight: appearance.width < 520
            Layout.fillWidth: false
            Layout.preferredWidth: tight ? 34 : 122
            Layout.maximumWidth: Layout.preferredWidth
            Layout.fillHeight: true
            spacing: 2
            Repeater {
                model: [[Language.text("Görünüm"), "appearance"], [Language.text("Ada"), "spark"], [Language.text("Alt bar"), "windows"], [Language.text("Genel"), "gear"],
                    [Language.text("Pencereler"), "layouts"], [Language.text("Yakalama"), "camera"], [Language.text("Konuşma"), "microphone"], [Language.text("Bildirimler"), "bell"], [Language.text("Kısayollar"), "editor"]]
                Button {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property bool current: appearance.query === "" && appearance.section === index
                    objectName: "settingsSection" + index
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    padding: 0
                    hoverEnabled: true
                    enabled: !appearance.trial
                    opacity: appearance.query ? 0.55 : 1
                    Accessible.name: modelData[0]
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    onClicked: { finder.clear(); appearance.section = index }
                    background: Rectangle {
                        radius: 11
                        color: entry.current ? "#2c2c2e" : entry.hovered ? "#1c1c1e" : "transparent"
                        border { width: entry.visualFocus ? 1.5 : 0; color: "#f0efea" }
                    }
                    contentItem: Item {
                        SymbolIcon {
                            id: sign
                            anchors { left: parent.left; leftMargin: 9; verticalCenter: parent.verticalCenter }
                            width: 16; height: 16
                            name: entry.modelData[1] ?? ""
                            ink: Tones.of(name)
                        }
                        Text {
                            visible: !side.tight
                            anchors { left: sign.right; leftMargin: 10; right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                            text: entry.modelData[0] ?? ""
                            elide: Text.ElideRight
                            color: entry.current ? "#ffffff" : "#a5a5aa"
                            font { family: appearance.panel.typeface; pixelSize: 12; weight: Font.DemiBold }
                        }
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }
        ScrollView {
            id: scroller
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: availableWidth
            contentHeight: body.implicitHeight
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

            ColumnLayout {
                id: body
                width: scroller.availableWidth
                spacing: 10

                ColumnLayout {
                    visible: appearance.section === 0 && appearance.query === ""
                    Layout.fillWidth: true
                    spacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 9
                        Text {
                            text: Language.text("Renk")
                            color: "#8e8e93"
                            font { family: appearance.panel.typeface; pixelSize: 11; weight: Font.DemiBold }
                        }
                        Repeater {
                            id: presetDots
                            model: appearance.panel.presets
                            delegate: Button {
                                id: card
                                required property var modelData
                                required property int index
                                readonly property bool automatic: modelData.id < 0
                                readonly property bool selected: (appearance.trial?.preset ?? appearance.panel.activeProfile) === modelData.id
                                objectName: "appearanceChoice" + index
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                Accessible.name: modelData.name + ", " + modelData.description
                                hoverEnabled: true
                                padding: 0
                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                onClicked: {
                                    if (appearance.trial)
                                        appearance.updateGlass("preset", modelData.id)
                                    else
                                        appearance.panel.selectAppearance(modelData.id)
                                }
                                background: Rectangle {
                                    radius: 14
                                    color: "transparent"
                                    border { width: card.selected ? 2 : card.visualFocus ? 1.5 : 0; color: "#f0efea" }
                                }
                                contentItem: Item {
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: card.selected ? 18 : card.hovered ? 23 : 21; height: width; radius: width / 2
                                        Behavior on width { NumberAnimation { duration: 110 } }
                                        // The automatic choice takes its colours from the wallpaper.
                                        gradient: Gradient {
                                            orientation: card.automatic ? Gradient.Horizontal : Gradient.Vertical
                                            GradientStop { position: 0; color: card.automatic ? "#ff9f0a" : Qt.lighter(card.modelData.tint, 1.08) }
                                            GradientStop { position: 0.5; color: card.automatic ? "#ff2d92" : card.modelData.tint }
                                            GradientStop { position: 1; color: card.automatic ? "#0a84ff" : Qt.darker(card.modelData.tint, 1.2) }
                                        }
                                    }
                                }
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                            text: appearance.panel.presets.find(entry => entry.id === (appearance.trial?.preset ?? appearance.panel.activeProfile))?.name ?? ""
                            color: appearance.panel.ink
                            font { family: appearance.panel.typeface; pixelSize: 12; weight: Font.DemiBold }
                        }
                    }
                    ColumnLayout {
                        visible: !appearance.trial
                        enabled: !appearance.panel.safeMode
                        Layout.fillWidth: true
                        spacing: 6
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: Language.text("Temalar")
                                color: appearance.panel.ink
                                font { family: appearance.panel.typeface; pixelSize: 12; weight: Font.DemiBold }
                            }
                            PanelButton {
                                objectName: "themeUndo"
                                visible: !!appearance.panel.lookBefore
                                Layout.preferredHeight: 24
                                text: Language.text("Önceki görünüme dön")
                                accent: appearance.panel.accent
                                onClicked: appearance.panel.applyTheme(appearance.panel.lookBefore, true)
                            }
                        }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: appearance.panel.builtInThemes.concat(appearance.panel.ownThemes)
                                Row {
                                    id: themeChip
                                    required property var modelData
                                    required property int index
                                    readonly property bool own: index >= appearance.panel.builtInThemes.length
                                    spacing: 1
                                    PanelButton {
                                        objectName: "themeChoice" + themeChip.index
                                        height: 26
                                        fontSize: 11
                                        text: themeChip.modelData.name
                                        symbol: "dot"
                                        iconSize: 11
                                        iconInk: appearance.panel.presets.find(entry => entry.id === themeChip.modelData.preset)?.tint ?? appearance.panel.ink
                                        accent: appearance.panel.accent
                                        selected: appearance.panel.wearsTheme(themeChip.modelData)
                                        onClicked: if (!selected) appearance.panel.applyTheme(themeChip.modelData)
                                    }
                                    PanelButton {
                                        objectName: "themeRemove" + themeChip.index
                                        visible: themeChip.own
                                        width: 22; height: 26
                                        text: Language.text("Temayı sil")
                                        symbol: "close"
                                        iconSize: 11
                                        iconOnly: true
                                        accent: appearance.panel.accent
                                        onClicked: appearance.panel.removeTheme(themeChip.modelData.name)
                                    }
                                }
                            }
                            PanelButton {
                                objectName: "themeAdd"
                                width: 30; height: 26
                                iconOnly: true
                                quiet: false
                                iconSize: 12
                                symbol: appearance.naming ? "close" : "plus"
                                text: Language.text("Şimdiki görünümü kaydet")
                                onClicked: { appearance.naming = !appearance.naming; if (appearance.naming) themeName.forceActiveFocus() }
                            }
                        }
                        RowLayout {
                            visible: appearance.naming
                            Layout.fillWidth: true
                            PanelTextField {
                                id: themeName
                                objectName: "themeName"
                                Layout.fillWidth: true
                                Layout.preferredHeight: 30
                                maximumLength: 24
                                placeholderText: Language.text("Şimdiki görünüme ad ver")
                                Accessible.name: placeholderText
                                onAccepted: saveTheme.click()
                            }
                            PanelButton {
                                id: saveTheme
                                objectName: "themeSave"
                                Layout.preferredHeight: 30
                                text: Language.text("Kaydet")
                                symbol: "plus"
                                iconSize: 13
                                enabled: themeName.text.trim() !== ""
                                accent: appearance.panel.accent
                                onClicked: { appearance.panel.saveTheme(themeName.text); themeName.clear(); appearance.naming = false }
                            }
                        }
                    }
                    RowLayout {
                        visible: !!appearance.trial
                        Layout.fillWidth: true
                        PanelButton {
                            Layout.preferredHeight: 30
                            objectName: "appearanceTrialPlain"
                            text: Language.text("Sade")
                            enabled: !appearance.panel.safeMode
                            onClicked: appearance.trial = Object.assign({}, appearance.trial, {
                                cornerRoundness: 20, glassTransparency: 0, shadowStrength: 0,
                                rimThickness: 0, rimTransparency: 100, rimColor: 0, blurBehind: 0, widgetSpacing: 6
                            })
                        }
                        PanelButton {
                            Layout.preferredHeight: 30
                            objectName: "appearanceTrialApply"
                            text: Language.text("Uygula")
                            enabled: !!appearance.trial
                            onClicked: {
                                const preset = appearance.trial.preset
                                if (Number.isInteger(preset) && preset >= -1 && preset <= 3)
                                    appearance.panel.selectAppearance(preset)
                                for (const key of Object.keys(appearance.trial)) {
                                    if (key !== "preset") appearance.panel.setGlassPreference(key, appearance.trial[key])
                                }
                                appearance.trial = null
                            }
                        }
                        PanelButton {
                            Layout.preferredHeight: 30
                            objectName: "appearanceTrialCancel"
                            text: Language.text("Vazgeç")
                            enabled: !!appearance.trial
                            onClicked: appearance.trial = null
                        }
                    }
                    ColumnLayout {
                        visible: !!appearance.trial
                        Layout.fillWidth: true
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 7
                            Repeater {
                                model: appearance.trial ? 2 : 0
                                delegate: GlassTrialSwatch {
                                    required property int index
                                    readonly property var values: index === 0 ? appearance.panel.glassPreferences
                                        : appearance.trial ?? appearance.panel.glassPreferences
                                    readonly property var colors: appearance.trialPreset(values)
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 140
                                    Layout.minimumWidth: 0
                                    label: index === 0 ? Language.text("Mevcut") : Language.text("Deneme")
                                    effectLabel: blurred ? Language.text("Bulanık") : Language.text("Keskin")
                                    imageName: "appearanceBackdrop" + index
                                    widgetSpacing: values.widgetSpacing ?? 8
                                    blurred: (values.blurBehind ?? 1) > 0
                                    glassRadius: 3 + values.cornerRoundness * 0.15
                                    material: appearance.trialMaterial(values)
                                    shade: colors.glass
                                    tint: colors.tint
                                    ink: appearance.panel.ink
                                    muted: appearance.panel.muted
                                }
                            }
                        }
                        CompactCheckBox {
                            objectName: "appearanceTrialBlur"
                            text: Language.text("Arka plan bulanıklığı")
                            checked: (appearance.trial?.blurBehind ?? 1) > 0
                            onToggled: if (appearance.trial) appearance.updateGlass("blurBehind", checked ? 1 : 0)
                        }
                        Text {
                            Layout.fillWidth: true
                            text: Language.text("Örnek arka plan. Canlı panel ancak uyguladığında değişir.")
                            color: appearance.panel.muted
                            font.pixelSize: 10
                            wrapMode: Text.WordWrap
                        }
                    }
                    ColumnLayout {
                        id: stagedSpacingSlot
                        Layout.fillWidth: true
                        visible: !!appearance.trial
                    }
                    PreferenceSlider {
                        Layout.fillWidth: true
                        panel: appearance.panel
                        parent: appearance.trial ? stagedSpacingSlot : normalSpacingSlot
                        preference: "widgetSpacing"
                        label: Language.text("Widget boşluğu")
                        maximum: 20
                        unit: " px"
                        fallback: 8
                    }
                    PanelButton {
                        objectName: "appearanceFine"
                        visible: !appearance.trial
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                        fontSize: 11
                        symbol: "sliders"
                        iconSize: 14
                        iconInk: Tones.of("sliders")
                        text: appearance.fine ? Language.text("İnce ayarları gizle") : Language.text("Köşe, cam, gölge ve kenar ayarları")
                        onClicked: appearance.fine = !appearance.fine
                    }
                    Rectangle {
                        visible: appearance.fine || !!appearance.trial
                        Layout.fillWidth: true
                        Layout.preferredHeight: sliders.implicitHeight + 12
                        radius: 11
                        color: "#0dffffff"
                        border.color: "#16ffffff"

                        ColumnLayout {
                            id: sliders
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 1
                            Repeater {
                                model: [
                                    { key: "cornerRoundness", title: Language.text("Köşe yuvarlaklığı"), maximum: 100 },
                                    { key: "glassTransparency", title: Language.text("Cam şeffaflığı"), maximum: 65 },
                                    { key: "shadowStrength", title: Language.text("Gölge şiddeti"), maximum: 100 },
                                    { key: "glowStrength", title: Language.text("Parlama"), maximum: 100, fallback: 60 },
                                    { key: "rimThickness", title: Language.text("Kenar kalınlığı"), maximum: 100 },
                                    { key: "rimTransparency", title: Language.text("Kenar saydamlığı"), maximum: 100 }
                                ]
                                delegate: PreferenceSlider {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    panel: appearance.panel
                                    preference: modelData.key
                                    label: modelData.title
                                    maximum: modelData.maximum
                                    fallback: modelData.fallback ?? 0
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 5

                                Text {
                                    Layout.preferredWidth: 116
                                    Layout.minimumWidth: 60
                                    text: Language.text("Kenar rengi")
                                    color: appearance.panel.ink
                                    elide: Text.ElideRight
                                    font { family: appearance.panel.typeface; pixelSize: 11; weight: Font.Medium }
                                }

                                Repeater {
                                    model: appearance.panel.rimColors
                                    delegate: Button {
                                        id: swatch
                                        required property int index
                                        required property var modelData
                                        readonly property bool selected: (appearance.trial ?? appearance.panel.glassPreferences).rimColor === index
                                        objectName: "rimColorChoice" + index
                                        Accessible.name: modelData.name
                                        Accessible.checkable: true
                                        Accessible.checked: selected
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 23
                                        Layout.maximumWidth: 28
                                        Layout.preferredHeight: 27
                                        padding: 0
                                        hoverEnabled: true
                                        ToolTip.text: modelData.name
                                        ToolTip.visible: hovered
                                        ToolTip.delay: 450
                                        onClicked: appearance.updateGlass("rimColor", index)
                                        background: Rectangle {
                                            radius: 6
                                            color: swatch.hovered || swatch.selected ? "#20ffffff" : "transparent"
                                            border.color: swatch.activeFocus || swatch.selected ? swatch.modelData.tone : "transparent"
                                        }
                                        contentItem: Item {
                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 12
                                                height: width
                                                radius: 3
                                                color: swatch.modelData.tone
                                            }
                                        }
                                    }
                                }
                                Item { Layout.fillWidth: true }
                            }
                        }
                    }
                    ColumnLayout {
                        id: normalSpacingSlot
                        Layout.fillWidth: true
                        visible: !appearance.trial && appearance.fine
                    }
                }
                Section {
                    index: 0
                    open: !appearance.trial
                    Group {
                        title: Language.text("Diğer sayfalar")
                        Link { objectName: "settingsPage-icons"; text: Language.text("İkonlar"); hint: Language.text("İkon paketleri, tek tek değiştirme"); symbol: "picture"; onClicked: appearance.panel.openIcons("") }
                        Link { objectName: "settingsPage-wallpapers"; text: Language.text("Duvar kâğıtları"); hint: Language.text("Canlı sahneler ve kilit ekranı da burada"); symbol: "sun"; onClicked: appearance.panel.toggle("wallpapers", true) }
                    }
                    Group {
                        title: Language.text("Rahatlık")
                        Toggle { text: Language.text("Arka plan bulanıklığı"); hint: Language.text("Cam şeffaflığı %15 ve üstündeyken görünür"); checked: (appearance.panel.glassPreferences.blurBehind ?? 1) > 0; enabled: !appearance.panel.safeMode; onToggled: appearance.updateGlass("blurBehind", checked ? 1 : 0) }
                        Toggle { text: Language.text("Hareketi azalt"); hint: Language.text("Açılma, büyüme ve zıplama animasyonları durur"); checked: appearance.panel.reducedMotion; onToggled: appearance.panel.reducedMotion = checked }
                        Toggle { text: Language.text("Hafif görünüm"); hint: Language.text("Işık, gölge ve bulanıklık kapanır, yavaş bilgisayar için"); checked: appearance.panel.lowEffects || appearance.panel.safeMode; enabled: !appearance.panel.safeMode; onToggled: appearance.panel.lowEffects = checked }
                    }
                }
                Section {
                    index: 1
                    Group {
                        title: Language.text("Açılış")
                        Line {
                            text: Language.text("Ada açılınca")
                            SegmentRow {
                                Layout.preferredWidth: 218
                                implicitHeight: 32
                                color: "#2b2b2e"
                                options: [{ value: "today", name: "openToday", label: Language.text("Bugün") }, { value: "music", name: "openMusic", label: Language.text("Müzik") },
                                    { value: "last", name: "openLast", label: Language.text("Son sekme") }]
                                chosen: appearance.panel.rememberTab ? "last" : appearance.panel.openMusic ? "music" : "today"
                                onPicked: value => { appearance.panel.rememberTab = value === "last"; appearance.panel.openMusic = value === "music" }
                            }
                        }
                    }
                    Group {
                        title: Language.text("Yer")
                        Toggle { objectName: "notchModeChoice"; text: Language.text("Pencere üstteyken çentiğe dönüş"); hint: Language.text("Fareyi üst ortaya götürünce iner"); checked: appearance.panel.notchMode; onToggled: appearance.panel.notchMode = checked }
                        Toggle { offered: !appearance.panel.notchMode; text: Language.text("İnce ada"); checked: appearance.panel.slimWhenMaximized; onToggled: appearance.panel.slimWhenMaximized = checked }
                        Toggle { objectName: "reserveTopChoice"; text: Language.text("Pencereler üst çubuğun altından başlasın"); checked: appearance.panel.reserveTop; onToggled: appearance.panel.reserveTop = checked }
                        Toggle { text: Language.text("Her ekranda üst çubuk ve çentik"); checked: appearance.panel.notchOnAllOutputs; onToggled: appearance.panel.notchOnAllOutputs = checked }
                        Link { objectName: "settingsPage-widgets"; text: Language.text("Widget düzeni"); hint: Language.text("Adanın iki yanında ne dursun"); symbol: "grid"; onClicked: appearance.panel.toggle("widgets", true) }
                    }
                    Group {
                        title: Language.text("Müzik ve ses")
                        Toggle { objectName: "replaceOsdChoice"; offered: !!appearance.panel.osd; text: Language.text("Ses ve parlaklık KDE kutusu yerine adada"); checked: appearance.panel.osd?.replacesDesktop ?? false; onToggled: appearance.panel.osd.replacesDesktop = checked }
                        Toggle { text: Language.text("Işıma çalan şarkının kapağına uysun"); checked: appearance.panel.coverGlow; onToggled: appearance.panel.coverGlow = checked }
                        Toggle { text: Language.text("Müzik sayfasında kapak renkleri"); checked: appearance.panel.coverBackdrop; onToggled: appearance.panel.coverBackdrop = checked }
                        Toggle { offered: !!appearance.panel.lyrics; text: Language.text("Müzik sayfasında şarkı sözleri"); hint: Language.text("Şarkı adı ve sanatçı lrclib.net’e sorulur"); checked: appearance.panel.lyricsShown; onToggled: appearance.panel.lyricsShown = checked }
                        Toggle { objectName: "lyricsIslandChoice"; offered: !!appearance.panel.lyrics; text: Language.text("Söylenen satır adada görünsün"); checked: appearance.panel.lyricsInIsland; onToggled: appearance.panel.lyricsInIsland = checked }
                    }
                    Group {
                        title: Language.text("Sunumda göster")
                        Repeater {
                            model: ["battery", "resources", "tokens", "calendar"]
                            delegate: Toggle {
                                required property string modelData
                                words: Language.text("Sunumda göster")
                                text: appearance.panel.widgetCatalog[modelData].name
                                checked: appearance.panel.presentationWidgets.includes(modelData)
                                onToggled: appearance.panel.setPresentationWidget(modelData, checked)
                            }
                        }
                    }
                }
                Section {
                    index: 2
                    Group {
                        title: Language.text("Boyut ve yer")
                        Line {
                            text: Language.text("Alt bar boyutu")
                            hint: Language.text("Alt bardaki ince çizgiden de çekebilirsin")
                            PanelSlider {
                                objectName: "dockSizeSlider"
                                Layout.preferredWidth: 130
                                Layout.preferredHeight: 24
                                from: 60; to: 130; stepSize: 1
                                accent: appearance.panel.accent
                                value: appearance.panel.dockSize
                                Accessible.name: Language.text("Alt bar boyutu")
                                onMoved: appearance.panel.dockSize = value
                            }
                            Text { Layout.preferredWidth: 36; horizontalAlignment: Text.AlignRight; text: appearance.panel.dockSize + "%"; color: "#d5d5d9"; font { family: appearance.panel.typeface; pixelSize: 11 } }
                        }
                        Toggle { objectName: "dockAutoHide"; text: Language.text("Pencere üstüne gelince alt bar gizlensin"); hint: Language.text("Fareyi alt kenara götürünce döner"); checked: appearance.panel.dockAutoHide; onToggled: appearance.panel.dockAutoHide = checked }
                        Toggle { text: Language.text("Her ekranda ayrı alt bar"); checked: appearance.panel.dockOnAllOutputs; onToggled: appearance.panel.dockOnAllOutputs = checked }
                    }
                    Group {
                        title: Language.text("Uygulama ikonları")
                        Toggle { text: Language.text("Aynı uygulamanın pencereleri tek ikonda"); checked: appearance.panel.dockGrouping; onToggled: appearance.panel.dockGrouping = checked }
                        Toggle { text: Language.text("İkonlar işaretçinin altında büyüsün"); checked: appearance.panel.dockMagnify; onToggled: appearance.panel.dockMagnify = checked }
                        Toggle { text: Language.text("Öndeki uygulamanın ikonuna tıklayınca küçült"); checked: appearance.panel.dockMinimize; onToggled: appearance.panel.dockMinimize = checked }
                        Toggle { text: Language.text("İkonlarda bildirim sayısı"); checked: appearance.panel.dockBadges; onToggled: appearance.panel.dockBadges = checked }
                        Link { objectName: "openIcons"; text: Language.text("İkonları değiştir"); hint: Language.text("Klasör için bir ikonu diğerinin üstünde bekletip bırak"); symbol: "picture"; onClicked: appearance.panel.openIcons("") }
                    }
                    Group {
                        title: Language.text("Sağ taraftaki bilgiler")
                        Toggle { text: Language.text("Alt barın sağında bilgiler"); hint: Language.text("Yer kaldıkça görünürler"); checked: appearance.panel.dockStatus; onToggled: appearance.panel.dockStatus = checked }
                        Flow {
                            readonly property bool wanted: appearance.panel.dockStatus && (appearance.query === "" || appearance.panel.dockCatalog.some(entry => appearance.fits(entry[1])))
                            Layout.fillWidth: true
                            Layout.topMargin: 3
                            Layout.bottomMargin: 6
                            visible: wanted
                            spacing: 5
                            Repeater {
                                model: appearance.panel.dockCatalog
                                PanelButton {
                                    required property var modelData
                                    readonly property var hidden: appearance.panel.dockHidden
                                    objectName: "dockPart-" + modelData[0]
                                    height: 26
                                    fontSize: 11
                                    ground: "#2b2b2e"
                                    text: modelData[1]
                                    accent: appearance.panel.accent
                                    selected: !hidden.includes(modelData[0])
                                    Accessible.checkable: true
                                    Accessible.checked: selected
                                    onClicked: appearance.panel.setDockPart(modelData[0], !selected)
                                }
                            }
                        }
                        Line {
                            id: limitLine
                            readonly property var sources: Array.from(appearance.panel.limits).filter(row => row.windows?.length > 0).map(row => row.source)
                            offered: appearance.panel.dockStatus && sources.length > 1 && !appearance.panel.dockHidden.includes("limits")
                            text: Language.text("Gösterilen limit")
                            Repeater {
                                model: [""].concat(limitLine.sources)
                                PanelButton {
                                    required property string modelData
                                    objectName: "dockLimit-" + modelData
                                    Layout.preferredHeight: 26
                                    fontSize: 11
                                    ground: "#2b2b2e"
                                    text: modelData || Language.text("En çok kalan")
                                    accent: appearance.panel.accent
                                    selected: appearance.panel.dockLimitSource === modelData
                                    onClicked: appearance.panel.dockLimitSource = modelData
                                }
                            }
                        }
                    }
                }
                Section {
                    index: 3
                    Group {
                        title: Language.text("Temel")
                        Line {
                            text: Language.text("Dil")
                            PanelComboBox {
                                objectName: "languageChoice"
                                Accessible.name: Language.text("Dil")
                                model: ["Türkçe", "English"]
                                currentIndex: appearance.panel.language === "en" ? 1 : 0
                                Layout.preferredWidth: 110
                                onActivated: index => appearance.panel.language = index === 1 ? "en" : "tr"
                            }
                        }
                        Line {
                            offered: panelOutput.outputs.length > 2
                            text: Language.text("Ekran")
                            words: Language.text("Panelin açılacağı ekran")
                            PanelComboBox {
                                id: panelOutput
                                objectName: "panelOutputChoice"
                                readonly property var outputs: [""].concat(Array.from(desktop.panelOutputs ?? []))
                                readonly property int chosen: Math.max(0, outputs.indexOf(desktop.panelOutputChoice ?? ""))
                                Accessible.name: Language.text("Panelin açılacağı ekran")
                                Layout.preferredWidth: 220
                                Layout.minimumWidth: 0
                                model: outputs.map(name => name ? desktop.outputLabel?.(name) ?? name : Language.text("Ana ekran (otomatik)"))
                                currentIndex: chosen
                                onActivated: index => {
                                    desktop.movePanel(outputs[index])
                                    currentIndex = Qt.binding(() => chosen)
                                }
                            }
                        }
                        Toggle { text: Language.text("Oturum açılışında çalıştır"); checked: desktop.startsAtLogin?.() ?? false
                            onToggled: if (!desktop.setStartsAtLogin(checked)) { checked = !checked; appearance.panel.report(Language.text("Başlangıç ayarı kaydedilemedi.")) } }
                        Toggle { text: Language.text("Yazılımsal çizim (sonraki açılışta)"); hint: Language.text("Yalnız ekranda bozulma varsa aç"); checked: appearance.panel.softwareRendering; onToggled: appearance.panel.softwareRendering = checked }
                    }
                    Group {
                        id: backups
                        title: Language.text("Yedek")
                        property url chosen: ""
                        property string message: ""
                        Line {
                            offered: !!appearance.panel.backup
                            text: Language.text("Ayarlar, notlar ve profiller")
                            words: Language.text("Yedek al")
                            PanelButton {
                                objectName: "backupCreate"
                                Layout.preferredHeight: 28
                                fontSize: 11
                                ground: "#2b2b2e"
                                text: Language.text("Yedek al")
                                onClicked: {
                                    backups.chosen = ""
                                    const file = String(appearance.panel.backup.create())
                                    backups.message = file ? Language.text("Kaydedildi: Belgeler/%1").arg(decodeURIComponent(file).split("/").pop())
                                        : Language.text("Yedek alınamadı.")
                                }
                            }
                            PanelButton { objectName: "backupChoose"; Layout.preferredHeight: 28; fontSize: 11; ground: "#2b2b2e"; text: Language.text("Yükle…"); onClicked: backupDialog.open() }
                        }
                        Text {
                            readonly property bool wanted: text !== "" && appearance.query === ""
                            visible: wanted
                            Layout.fillWidth: true
                            Layout.bottomMargin: 6
                            text: backups.message
                            textFormat: Text.PlainText
                            wrapMode: Text.WordWrap
                            color: "#d5d5d9"
                            font { family: appearance.panel.typeface; pixelSize: 11 }
                        }
                        PanelButton {
                            readonly property bool wanted: String(backups.chosen) !== "" && appearance.query === ""
                            objectName: "backupRestore"
                            visible: wanted
                            Layout.bottomMargin: 6
                            text: Language.text("Yükle ve yeniden başlat")
                            selected: true
                            accent: appearance.panel.accent
                            onClicked: {
                                if (appearance.panel.backup.restore(backups.chosen)) appearance.panel.backup.restart()
                                else { backups.chosen = ""; backups.message = Language.text("Yedek yüklenemedi. Hiçbir ayar değişmedi.") }
                            }
                        }
                    }
                    Group {
                        title: Language.text("Bakım")
                        Link { offered: !!appearance.panel.disk; text: Language.text("Disk temizliği"); hint: Language.text("Büyük dosyalar, eski indirilenler, çöp"); symbol: "trash"; onClicked: appearance.panel.toggle("disk", true) }
                        Link { offered: appearance.panel.updates?.available === true; text: Language.text("Güncellemeler"); hint: Language.text("%1 güncelleme bekliyor").arg(appearance.panel.updates?.count ?? 0); symbol: "refresh"; onClicked: appearance.panel.toggle("updates", true) }
                        Link { objectName: "showTour"; text: Language.text("Tanıtımı göster"); symbol: "spark"; onClicked: appearance.panel.mode = "tour" }
                    }
                }
                Section {
                    index: 4
                    Group {
                        title: Language.text("Pencereler")
                        Toggle { objectName: "snapChoice"; offered: !!appearance.panel.snap; text: Language.text("Yerleşim kutuları"); hint: Language.text("Pencereyi ekranın üst ortasına sürükleyince çıkar"); checked: appearance.panel.snap?.enabled ?? false; onToggled: appearance.panel.snap.enabled = checked }
                        Toggle {
                            objectName: "switcherChoice"
                            readonly property var source: typeof prizmaSwitcher === "undefined" ? null : prizmaSwitcher
                            offered: !!source
                            text: Language.text("Alt+Tab Prizma görünümünde")
                            hint: Language.text("Pencereler canlı önizlemeyle görünür")
                            checked: source?.enabled ?? false
                            onToggled: source.enabled = checked
                        }
                        Toggle { offered: !!appearance.panel.game; text: Language.text("Tam ekran oyunda oyun moduna geç"); hint: Language.text("Bildirimler bekler, animasyonlar durur"); checked: appearance.panel.game?.automatic ?? false; onToggled: appearance.panel.game.automatic = checked }
                    }
                    Group {
                        title: Language.text("Düzenler")
                        Link { objectName: "settingsPage-profiles"; text: Language.text("Profiller"); hint: Language.text("Pencere düzenini kaydet, tek tıkla geri getir"); symbol: "layouts"; onClicked: appearance.panel.toggle("profiles", true) }
                        Link { objectName: "workspaceRulesButton"; text: Language.text("Ekran kuralları"); hint: Language.text("Ekran takılıp çıkarılınca ne olsun"); symbol: "windows"; onClicked: appearance.panel.toggle("rules", true) }
                    }
                }
                Section {
                    index: 5
                    Group {
                        title: Language.text("Ekran kaydı")
                        Line {
                            id: recordLine
                            readonly property var outputs: Array.from(desktop.panelOutputs ?? []).filter(Boolean)
                            offered: outputs.length > 1
                            text: Language.text("Kaydedilen ekran")
                            PanelComboBox {
                                objectName: "recordChoice"
                                Layout.preferredWidth: 200
                                Accessible.name: Language.text("Kaydedilen ekran")
                                model: recordLine.outputs.map(name => desktop.outputLabel?.(name) ?? name)
                                currentIndex: Math.max(0, recordLine.outputs.indexOf(appearance.panel.recordTarget))
                                onActivated: index => appearance.panel.recordOutput = recordLine.outputs[index]
                            }
                        }
                        Toggle { text: Language.text("Bilgisayarın sesi"); checked: appearance.panel.recordSound; onToggled: appearance.panel.recordSound = checked }
                        Toggle { text: Language.text("Mikrofon"); hint: Language.text("Son saniyeler ve ekran kaydı için geçerli"); checked: appearance.panel.recordMicrophone; onToggled: appearance.panel.recordMicrophone = checked }
                    }
                    Group {
                        title: Language.text("Son saniyeler")
                        Line {
                            text: Language.text("Son anı sakla")
                            hint: Language.text("Yalnız bellekte durur")
                            SegmentRow {
                                Layout.preferredWidth: 200
                                implicitHeight: 32
                                color: "#2b2b2e"
                                options: [{ value: "off", name: "settingsMoment-off", label: Language.text("Kapalı") }, { value: "games", name: "settingsMoment-games", label: Language.text("Oyunda") }, { value: "always", name: "settingsMoment-always", label: Language.text("Hep") }]
                                chosen: appearance.panel.momentMode
                                onPicked: value => appearance.panel.momentMode = value
                            }
                        }
                        Line {
                            offered: appearance.panel.momentMode !== "off"
                            text: Language.text("Ne kadarı saklansın")
                            SegmentRow {
                                Layout.preferredWidth: 200
                                implicitHeight: 32
                                color: "#2b2b2e"
                                options: [15, 30, 60, 120].map(seconds => ({ value: seconds, name: "settingsSeconds-" + seconds, label: Language.text("%1 sn").arg(seconds) }))
                                chosen: appearance.panel.momentSeconds
                                onPicked: value => appearance.panel.momentSeconds = value
                            }
                        }
                    }
                    Group {
                        title: Language.text("Araçlar")
                        Link { text: Language.text("Yakalama ve kısayollar"); hint: Language.text("Görüntü, GIF, karekod, renk, yazı kopyalama"); symbol: "camera"; onClicked: appearance.panel.toggle("record", true) }
                    }
                }
                Section {
                    index: 6
                    Group {
                        title: Language.text("Konuşarak yazma")
                        Text {
                            readonly property bool wanted: appearance.fits(text)
                            visible: wanted
                            Layout.fillWidth: true
                            Layout.topMargin: 5
                            Layout.bottomMargin: 6
                            wrapMode: Text.WordWrap
                            text: !appearance.speech?.available ? Language.text("Konuşma tanıma programı yok. whisper-cpp paketini kurarsan burası açılır.")
                                : appearance.speech.ready ? Language.text("%1 ile başla, konuş, aynı kısayolla bitir. Söylediğin, yazdığın yere gelir. Ses bilgisayarından çıkmaz.").arg(appearance.keyText("dictate") || "Meta+Shift+" + Language.text("Boşluk"))
                                : Language.text("İsteğe bağlı. Kullanmak için bir dil modeli indir. İndirmezsen hiçbir yerde görünmez.")
                            color: "#d5d5d9"
                            lineHeight: 1.15
                            font { family: appearance.panel.typeface; pixelSize: 12 }
                        }
                        Repeater {
                            model: 2
                            Line {
                                id: speechLine
                                required property int index
                                readonly property var entry: Array.from(appearance.speech?.models ?? [])[index] ?? ({})
                                readonly property bool busy: (appearance.speech?.stage ?? "") !== ""
                                offered: appearance.speech?.available === true && !!entry.id
                                text: (entry.id === "large" ? Language.text("Büyük model") : Language.text("Küçük model")) + " · " + (entry.size ?? 0) + " MB"
                                hint: entry.id === "large" ? Language.text("Türkçede daha doğru, ekran kartı desteği yoksa yavaş") : Language.text("Az yer kaplar, daha çok hata yapar")
                                words: Language.text("Konuşarak yazma")
                                PanelButton {
                                    objectName: "speechGet-" + (speechLine.entry.id ?? "")
                                    visible: !speechLine.entry.has
                                    Layout.preferredHeight: 28
                                    fontSize: 11
                                    ground: "#2b2b2e"
                                    enabled: speechLine.entry.fetching === true || !speechLine.busy
                                    selected: speechLine.entry.fetching !== true && speechLine.entry.suggested === true && !appearance.speech.ready
                                    text: speechLine.entry.fetching ? Language.text("İptal et") + " · %" + appearance.speech.fetched : Language.text("İndir")
                                    onClicked: speechLine.entry.fetching ? appearance.speech.cancel() : appearance.speech.fetch(speechLine.entry.id)
                                }
                                PanelButton {
                                    objectName: "speechUse-" + (speechLine.entry.id ?? "")
                                    visible: speechLine.entry.has === true
                                    Layout.preferredHeight: 28
                                    fontSize: 11
                                    ground: "#2b2b2e"
                                    selected: speechLine.entry.chosen === true
                                    text: selected ? Language.text("Kullanılıyor") : Language.text("Kullan")
                                    onClicked: appearance.speech.choose(speechLine.entry.id)
                                }
                                PanelButton {
                                    objectName: "speechDrop-" + (speechLine.entry.id ?? "")
                                    visible: speechLine.entry.has === true
                                    enabled: !speechLine.busy
                                    Layout.preferredWidth: 28; Layout.preferredHeight: 28
                                    iconOnly: true
                                    symbol: "trash"; iconSize: 14; iconInk: "#ff6961"
                                    text: Language.text("Modeli sil")
                                    onClicked: appearance.speech.remove(speechLine.entry.id)
                                }
                            }
                        }
                        Link { offered: appearance.speech?.ready === true; text: Language.text("Konuşmaya başla"); symbol: "microphone"; onClicked: appearance.panel.dictate() }
                    }
                }
                Section {
                    index: 7
                    Group {
                        title: Language.text("Uyarılar")
                        Toggle { text: Language.text("Disk, bellek ve sıcaklık uyarıları"); hint: Language.text("Disk ya da bellek dolunca, işlemci çok ısınınca"); checked: appearance.panel.systemWarnings; onToggled: appearance.panel.systemWarnings = checked }
                        Link { offered: !!appearance.panel.timeLimits; text: Language.text("Süre sınırları"); hint: Language.text("Site ve uygulamalar için günlük süre"); symbol: "timer"; onClicked: appearance.panel.toggle("limits", true) }
                        Toggle { offered: !!appearance.panel.dayLog; text: Language.text("Süre tut"); hint: Language.text("Gün özeti için, yalnız bu bilgisayarda, yedi gün"); checked: appearance.panel.dayLog?.enabled ?? false; onToggled: appearance.panel.dayLog.enabled = checked }
                    }
                    Group {
                        title: Language.text("Yapay zekâ ve işler")
                        Toggle { objectName: "answerApprovalsChoice"; offered: !!appearance.panel.approvalSource; text: Language.text("Claude’un izin isteklerini adada cevapla"); checked: appearance.panel.approvalSource?.enabled ?? false; onToggled: appearance.panel.approvalSource.enabled = checked }
                        Toggle { text: Language.text("Tamamlanan AI işleri için bildirim"); checked: appearance.panel.completionPopups; onToggled: appearance.panel.completionPopups = checked }
                        Toggle {
                            offered: desktop.blenderInstalled?.() ?? false
                            text: Language.text("Blender render’larını izle")
                            hint: Language.text("Değiştirince Blender’ı yeniden başlat")
                            checked: desktop.blenderWatched?.() ?? false
                            onToggled: if (!desktop.setBlenderWatched(checked)) { checked = !checked; appearance.panel.report(Language.text("Blender betiği yazılamadı.")) }
                        }
                    }
                }
                Section {
                    index: 8
                    Group {
                        title: Language.text("Kısayollar")
                        Repeater {
                            model: [["command-palette", Language.text("Arama")], ["clipboard-history", Language.text("Pano geçmişi")], ["snip", Language.text("Alan yakala ve düzenle")], ["record", Language.text("Ekran kaydı")],
                                ["moment", Language.text("Son anı kaydet")], ["gif", "GIF"], ["code", Language.text("Karekod oku")], ["copy-text", Language.text("Yazı kopyala")], ["pick-color", Language.text("Renk seç")],
                                ["emoji", Language.text("Emoji ve simgeler")], ["notes", Language.text("Notlar")], ["translate", Language.text("Seçili metni çevir")], ["game", Language.text("Oyun paneli")], ["dictate", Language.text("Konuşarak yazma")]]
                            Line {
                                id: keyLine
                                required property var modelData
                                readonly property string keys: appearance.keyText(modelData[0])
                                offered: modelData[0] !== "dictate" || appearance.speech?.ready === true
                                implicitHeight: 28
                                text: modelData[1]
                                words: Language.text("Kısayollar") + " " + keys
                                Repeater {
                                    model: keyLine.keys ? keyLine.keys.split("+") : ["–"]
                                    Rectangle {
                                        required property string modelData
                                        Layout.preferredWidth: Math.max(20, cap.implicitWidth + 12)
                                        Layout.preferredHeight: 20
                                        radius: 6
                                        color: "#333336"
                                        Text { id: cap; anchors.centerIn: parent; text: parent.modelData; color: "#f5f5f7"; font { family: appearance.panel.typeface; pixelSize: 10; weight: Font.DemiBold } }
                                    }
                                }
                            }
                        }
                        Link { offered: typeof desktop.openShortcutSettings === "function"; text: Language.text("Kısayolları değiştir"); hint: Language.text("KDE ayarlarında Prizma’yı seç"); symbol: "gear"; onClicked: if (desktop.openShortcutSettings()) appearance.panel.mode = "" }
                    }
                }
                Text {
                    objectName: "settingsNothing"
                    visible: appearance.query !== "" && body.implicitHeight < 60
                    Layout.fillWidth: true
                    Layout.topMargin: 26
                    horizontalAlignment: Text.AlignHCenter
                    text: Language.text("Böyle bir ayar yok.")
                    color: "#8e8e93"
                    font { family: appearance.panel.typeface; pixelSize: 12 }
                }
            }
        }
        FileDialog {
            id: backupDialog
            title: Language.text("Prizma yedeğini seç")
            fileMode: FileDialog.OpenFile
            nameFilters: ["JSON (*.json)"]
            onAccepted: appearance.considerBackup(selectedFile)
        }

        component Section: ColumnLayout {
            id: part
            required property int index
            property bool open: true
            readonly property bool wanted: open && appearance.shows(index) && Array.from(children).some(group => group.wanted === true)
            visible: wanted
            Layout.fillWidth: true
            spacing: 10
        }
        // Lines that belong together, on one card.
        component Group: ColumnLayout {
            id: group
            property string title
            default property alias lines: stack.data
            readonly property bool wanted: Array.from(stack.children).some(line => line.wanted === true)
            visible: wanted
            Layout.fillWidth: true
            spacing: 4
            Text {
                Layout.leftMargin: 4
                text: group.title
                color: "#8e8e93"
                font { family: appearance.panel.typeface; pixelSize: 11; weight: Font.DemiBold }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: stack.implicitHeight + 8
                radius: 14
                color: "#1c1c1e"
                ColumnLayout {
                    id: stack
                    anchors { fill: parent; leftMargin: 11; rightMargin: 9; topMargin: 4; bottomMargin: 4 }
                    spacing: 1
                }
            }
        }
        component Toggle: CompactCheckBox {
            property bool offered: true
            property string words: ""
            readonly property bool wanted: offered && appearance.fits(text + " " + hint + " " + words)
            visible: wanted
        }
        component Line: Item {
            id: line
            property string text
            property string hint: ""
            property string words: ""
            property bool offered: true
            default property alias controls: holder.data
            readonly property bool wanted: offered && appearance.fits(text + " " + hint + " " + words)
            visible: wanted
            Layout.fillWidth: true
            implicitHeight: 40
            Column {
                anchors { left: parent.left; leftMargin: 2; right: holder.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                spacing: 1
                Text { width: parent.width; text: line.text; textFormat: Text.PlainText; elide: Text.ElideRight; color: appearance.panel.ink; font { family: appearance.panel.typeface; pixelSize: 12 } }
                Text { width: parent.width; visible: text !== ""; text: line.hint; textFormat: Text.PlainText; elide: Text.ElideRight; color: "#8e8e93"; font { family: appearance.panel.typeface; pixelSize: 10 } }
            }
            RowLayout { id: holder; anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 5 }
        }
        // Leads to a page of its own.
        component Link: Button {
            id: link
            property string symbol
            property string hint: ""
            property string words: ""
            property bool offered: true
            readonly property bool wanted: offered && appearance.fits(text + " " + hint + " " + words)
            visible: wanted
            Layout.fillWidth: true
            Layout.leftMargin: -6
            Layout.rightMargin: -4
            implicitHeight: hint ? 42 : 32
            padding: 0
            hoverEnabled: true
            Accessible.name: text
            Accessible.description: hint
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            background: Rectangle { radius: 11; color: link.down ? "#333336" : link.hovered ? "#2b2b2e" : "transparent"; border { width: link.visualFocus ? 1.5 : 0; color: "#f0efea" } }
            contentItem: Item {
                SymbolIcon { id: mark; anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter } width: 16; height: 16; name: link.symbol; ink: Tones.of(link.symbol) }
                Column {
                    anchors { left: mark.right; leftMargin: 10; right: chevron.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    spacing: 1
                    Text { width: parent.width; text: link.text; elide: Text.ElideRight; color: appearance.panel.ink; font { family: appearance.panel.typeface; pixelSize: 12 } }
                    Text { width: parent.width; visible: text !== ""; text: link.hint; elide: Text.ElideRight; color: "#8e8e93"; font { family: appearance.panel.typeface; pixelSize: 10 } }
                }
                SymbolIcon { id: chevron; anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } width: 12; height: 12; name: "forward"; ink: "#6b6b70" }
            }
        }

        component PreferenceSlider: RowLayout {
            id: setting
            required property var panel
            required property string preference
            required property string label
            required property int maximum
            property string unit: "%"
            property int fallback: 0
            spacing: 8

            Text {
                Layout.preferredWidth: 116
                elide: Text.ElideRight
                text: setting.label
                color: setting.panel.ink
                font { family: setting.panel.typeface; pixelSize: 11; weight: Font.Medium }
            }
            PanelSlider {
                id: slider
                accent: setting.panel.accent
                objectName: setting.preference + "Slider"
                Layout.fillWidth: true
                Layout.preferredHeight: 23
                Accessible.name: setting.label
                from: 0
                to: setting.maximum
                stepSize: 1
                value: (appearance.trial ?? setting.panel.glassPreferences)[setting.preference] ?? setting.fallback
                onMoved: appearance.updateGlass(setting.preference, Math.round(value))
            }
            Text {
                Layout.preferredWidth: 34
                horizontalAlignment: Text.AlignRight
                text: Math.round(slider.value) + setting.unit
                color: setting.panel.muted
                font { family: setting.panel.typeface; pixelSize: 11 }
            }
        }
    }
}
