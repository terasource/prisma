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
    property int section: panel.settingsSection
    property bool naming: false
    // The many sliders stay folded until they are wanted.
    property bool fine: false
    onSectionChanged: scroller.contentItem.contentY = 0
    Component.onCompleted: {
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
        PanelButton {
            objectName: "appearancePreviewButton"
            visible: appearance.section === 0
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
            Layout.preferredWidth: tight ? 34 : 132
            Layout.maximumWidth: Layout.preferredWidth
            Layout.fillHeight: true
            spacing: 2
            Repeater {
                model: [[Language.text("Işık ve renk"), "appearance", ""], [Language.text("Ada"), "spark", ""], [Language.text("Alt bar"), "windows", ""], [Language.text("Genel"), "cpu", ""],
                    [], [Language.text("İkonlar"), "picture", "icons"], [Language.text("Duvar kâğıtları"), "sun", "wallpapers"], [Language.text("Widget düzeni"), "grid", "widgets"],
                    [Language.text("Profiller"), "layouts", "profiles"], [Language.text("Ekran kuralları"), "windows", "rules"], [Language.text("Tanıtım"), "note", "tour"]]
                Button {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property bool gap: modelData.length === 0
                    readonly property bool current: !gap && modelData[2] === "" && appearance.section === index
                    objectName: gap ? "" : modelData[2] ? "settingsPage-" + modelData[2] : "settingsSection" + index
                    enabled: !gap
                    Layout.fillWidth: true
                    Layout.preferredHeight: gap ? 9 : 28
                    padding: 0
                    hoverEnabled: true
                    Accessible.name: gap ? "" : modelData[0]
                    HoverHandler { cursorShape: entry.gap ? Qt.ArrowCursor : Qt.PointingHandCursor }
                    onClicked: {
                        if (!modelData[2]) appearance.section = index
                        else if (modelData[2] === "icons") appearance.panel.openIcons("")
                        else appearance.panel.toggle(modelData[2], true)
                    }
                    background: Rectangle {
                        radius: 11
                        color: entry.current ? "#2c2c2e" : entry.hovered && !entry.gap ? "#1c1c1e" : "transparent"
                        border { width: entry.visualFocus ? 1.5 : 0; color: "#f0efea" }
                        Rectangle { visible: entry.gap; anchors.centerIn: parent; width: parent.width - 16; height: 1; color: "#2c2c2e" }
                        Rectangle { visible: entry.current && !side.tight; anchors { right: parent.right; rightMargin: 11; verticalCenter: parent.verticalCenter } width: 4; height: 4; radius: 1.2; color: "#ffffff" }
                    }
                    contentItem: Item {
                        SymbolIcon {
                            id: sign
                            visible: !entry.gap
                            anchors { left: parent.left; leftMargin: 9; verticalCenter: parent.verticalCenter }
                            width: 16; height: 16
                            name: entry.modelData[1] ?? ""
                            ink: Tones.of(name)
                        }
                        Text {
                            visible: !entry.gap && !side.tight
                            anchors { left: sign.right; leftMargin: 10; right: parent.right; rightMargin: entry.current ? 20 : 4; verticalCenter: parent.verticalCenter }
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
                spacing: 8

                ColumnLayout {
                    visible: appearance.section === 0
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
                    RowLayout {
                        visible: !appearance.trial
                        Layout.fillWidth: true
                        CompactCheckBox {
                            text: Language.text("Arka plan bulanıklığı")
                            checked: (appearance.panel.glassPreferences.blurBehind ?? 1) > 0
                            enabled: !appearance.panel.safeMode
                            onToggled: appearance.updateGlass("blurBehind", checked ? 1 : 0)
                        }
                    }
                    ColumnLayout {
                        id: normalSpacingSlot
                        Layout.fillWidth: true
                        visible: !appearance.trial && appearance.fine
                    }
                }
                ColumnLayout {
                    visible: appearance.section === 1
                    Layout.fillWidth: true
                    spacing: 3
                    PanelButton {
                        objectName: "showTour"
                        text: Language.text("Tanıtımı göster")
                        symbol: "spark"
                        iconSize: 14
                        onClicked: appearance.panel.mode = "tour"
                    }
                    CompactCheckBox {
                        objectName: "switcherChoice"
                        readonly property var source: typeof prizmaSwitcher === "undefined" ? null : prizmaSwitcher
                        visible: !!source
                        text: Language.text("Alt+Tab Prizma görünümünde, canlı önizlemeyle")
                        checked: source?.enabled ?? false
                        onToggled: source.enabled = checked
                    }
                    Text { text: Language.text("Ada açılınca"); color: appearance.panel.ink; font { family: appearance.panel.typeface; pixelSize: 12; weight: Font.DemiBold } }
                    SegmentRow {
                        Layout.fillWidth: true
                        implicitHeight: 34
                        options: [{ value: "today", name: "openToday", label: Language.text("Bugün") }, { value: "music", name: "openMusic", label: Language.text("Müzik") },
                            { value: "last", name: "openLast", label: Language.text("Son sekme") }]
                        chosen: appearance.panel.rememberTab ? "last" : appearance.panel.openMusic ? "music" : "today"
                        onPicked: value => { appearance.panel.rememberTab = value === "last"; appearance.panel.openMusic = value === "music" }
                    }
                    CompactCheckBox {
                        objectName: "notchModeChoice"
                        text: Language.text("Pencere üstteyken çentiğe dönüş")
                        checked: appearance.panel.notchMode
                        onToggled: appearance.panel.notchMode = checked
                    }
                    CompactCheckBox {
                        text: Language.text("Her ekranda üst çubuk ve çentik")
                        checked: appearance.panel.notchOnAllOutputs
                        onToggled: appearance.panel.notchOnAllOutputs = checked
                    }
                    CompactCheckBox {
                        objectName: "reserveTopChoice"
                        text: Language.text("Pencereler üst çubuğun altından başlasın")
                        checked: appearance.panel.reserveTop
                        onToggled: appearance.panel.reserveTop = checked
                    }
                    CompactCheckBox { text: Language.text("İnce ada"); visible: !appearance.panel.notchMode; checked: appearance.panel.slimWhenMaximized; onToggled: appearance.panel.slimWhenMaximized = checked }
                    CompactCheckBox {
                        objectName: "replaceOsdChoice"
                        visible: !!appearance.panel.osd
                        text: Language.text("Ses ve parlaklık KDE kutusu yerine adada")
                        checked: appearance.panel.osd?.replacesDesktop ?? false
                        onToggled: appearance.panel.osd.replacesDesktop = checked
                    }
                    CompactCheckBox {
                        text: Language.text("Işıma çalan şarkının kapağına uysun")
                        checked: appearance.panel.coverGlow
                        onToggled: appearance.panel.coverGlow = checked
                    }
                    CompactCheckBox {
                        objectName: "lyricsIslandChoice"
                        visible: !!appearance.panel.lyrics
                        text: Language.text("Söylenen satır adada görünsün")
                        checked: appearance.panel.lyricsInIsland
                        onToggled: appearance.panel.lyricsInIsland = checked
                    }
                    CompactCheckBox {
                        objectName: "answerApprovalsChoice"
                        visible: !!appearance.panel.approvalSource
                        text: Language.text("Claude’un izin isteklerini adada cevapla")
                        checked: appearance.panel.approvalSource?.enabled ?? false
                        onToggled: appearance.panel.approvalSource.enabled = checked
                    }
                    CompactCheckBox {
                        text: Language.text("Tamamlanan AI işleri için bildirim")
                        checked: appearance.panel.completionPopups
                        onToggled: appearance.panel.completionPopups = checked
                    }
                    CompactCheckBox {
                        visible: desktop.blenderInstalled?.() ?? false
                        text: Language.text("Blender render’larını izle (Blender’ı yeniden başlat)")
                        checked: desktop.blenderWatched?.() ?? false
                        onToggled: if (!desktop.setBlenderWatched(checked)) { checked = !checked; appearance.panel.report(Language.text("Blender betiği yazılamadı.")) }
                    }
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        Label { Layout.columnSpan: 2; text: Language.text("Sunumda göster"); color: appearance.panel.ink; font { pixelSize: 12; weight: Font.DemiBold } }
                        Repeater {
                            model: ["battery", "resources", "tokens", "calendar"]
                            delegate: CompactCheckBox {
                                required property string modelData
                                text: appearance.panel.widgetCatalog[modelData].name
                                checked: appearance.panel.presentationWidgets.includes(modelData)
                                onToggled: appearance.panel.setPresentationWidget(modelData, checked)
                            }
                        }
                    }
                }
                ColumnLayout {
                    visible: appearance.section === 2
                    Layout.fillWidth: true
                    spacing: 3
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Text {
                            text: Language.text("Alt bar boyutu")
                            color: appearance.panel.ink
                            font { family: appearance.panel.typeface; pixelSize: 12; weight: Font.Medium }
                        }
                        PanelSlider {
                            objectName: "dockSizeSlider"
                            Layout.fillWidth: true
                            Layout.preferredHeight: 24
                            from: 60; to: 130; stepSize: 1
                            accent: appearance.panel.accent
                            value: appearance.panel.dockSize
                            Accessible.name: Language.text("Alt bar boyutu")
                            onMoved: appearance.panel.dockSize = value
                        }
                        Text {
                            Layout.preferredWidth: 38
                            horizontalAlignment: Text.AlignRight
                            text: appearance.panel.dockSize + "%"
                            color: appearance.panel.muted
                            font { family: appearance.panel.typeface; pixelSize: 11 }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: Language.text("Alt bardaki ince çizgiyi basılı tutup yukarı aşağı çekerek de ayarlayabilirsin.")
                        wrapMode: Text.WordWrap
                        color: appearance.panel.muted
                        font { family: appearance.panel.typeface; pixelSize: 10 }
                    }
                    CompactCheckBox {
                        text: Language.text("Alt barda aynı uygulamanın pencerelerini birleştir")
                        checked: appearance.panel.dockGrouping
                        onToggled: appearance.panel.dockGrouping = checked
                    }
                    CompactCheckBox {
                        text: Language.text("İkonlar işaretçinin altında büyüsün")
                        checked: appearance.panel.dockMagnify
                        onToggled: appearance.panel.dockMagnify = checked
                    }
                    PanelButton {
                        objectName: "openIcons"
                        text: Language.text("İkonları değiştir")
                        symbol: "picture"
                        iconSize: 14
                        iconInk: Tones.of("picture")
                        onClicked: appearance.panel.openIcons("")
                    }
                    CompactCheckBox {
                        objectName: "dockAutoHide"
                        text: Language.text("Pencere üstüne gelince alt bar gizlensin")
                        checked: appearance.panel.dockAutoHide
                        onToggled: appearance.panel.dockAutoHide = checked
                    }
                    CompactCheckBox {
                        text: Language.text("Öndeki uygulamanın ikonuna tıklayınca küçült")
                        checked: appearance.panel.dockMinimize
                        onToggled: appearance.panel.dockMinimize = checked
                    }
                    CompactCheckBox {
                        text: Language.text("İkonlarda bildirim sayısı")
                        checked: appearance.panel.dockBadges
                        onToggled: appearance.panel.dockBadges = checked
                    }
                    CompactCheckBox {
                        text: Language.text("Alt barın sağında bilgiler")
                        checked: appearance.panel.dockStatus
                        onToggled: appearance.panel.dockStatus = checked
                    }
                    Flow {
                        Layout.fillWidth: true
                        visible: appearance.panel.dockStatus
                        spacing: 6
                        Repeater {
                            model: appearance.panel.dockCatalog
                            PanelButton {
                                required property var modelData
                                readonly property var hidden: appearance.panel.dockHidden
                                objectName: "dockPart-" + modelData[0]
                                height: 27
                                text: modelData[1]
                                accent: appearance.panel.accent
                                selected: !hidden.includes(modelData[0])
                                Accessible.checkable: true
                                Accessible.checked: selected
                                onClicked: appearance.panel.setDockPart(modelData[0], !selected)
                            }
                        }
                    }
                    Flow {
                        Layout.fillWidth: true
                        readonly property var sources: Array.from(appearance.panel.limits).filter(row => row.windows?.length > 0).map(row => row.source)
                        visible: appearance.panel.dockStatus && sources.length > 1 && !appearance.panel.dockHidden.includes("limits")
                        spacing: 6
                        Text {
                            height: 27
                            verticalAlignment: Text.AlignVCenter
                            text: Language.text("Gösterilen limit")
                            color: appearance.panel.muted
                            font { family: appearance.panel.typeface; pixelSize: 11 }
                        }
                        Repeater {
                            model: [""].concat(parent.sources)
                            PanelButton {
                                required property string modelData
                                objectName: "dockLimit-" + modelData
                                height: 27
                                text: modelData || Language.text("En çok kalan")
                                accent: appearance.panel.accent
                                selected: appearance.panel.dockLimitSource === modelData
                                onClicked: appearance.panel.dockLimitSource = modelData
                            }
                        }
                    }
                    CompactCheckBox {
                        text: Language.text("Her ekranda ayrı alt bar")
                        checked: appearance.panel.dockOnAllOutputs
                        onToggled: appearance.panel.dockOnAllOutputs = checked
                    }
                }
                ColumnLayout {
                    visible: appearance.section === 3
                    Layout.fillWidth: true
                    spacing: 3
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: Language.text("Dil")
                            color: appearance.panel.ink
                            font { family: appearance.panel.typeface; pixelSize: 13 }
                        }
                        PanelComboBox {
                            objectName: "languageChoice"
                            Accessible.name: Language.text("Dil")
                            model: ["Türkçe", "English"]
                            currentIndex: appearance.panel.language === "en" ? 1 : 0
                            Layout.preferredWidth: 96
                            onActivated: index => appearance.panel.language = index === 1 ? "en" : "tr"
                        }
                        Text {
                            visible: panelOutput.visible
                            Layout.leftMargin: 6
                            text: Language.text("Ekran")
                            color: appearance.panel.ink
                            font { family: appearance.panel.typeface; pixelSize: 13 }
                        }
                        PanelComboBox {
                            id: panelOutput
                            objectName: "panelOutputChoice"
                            readonly property var outputs: [""].concat(Array.from(desktop.panelOutputs ?? []))
                            readonly property int chosen: Math.max(0, outputs.indexOf(desktop.panelOutputChoice ?? ""))
                            visible: outputs.length > 2
                            Accessible.name: Language.text("Panelin açılacağı ekran")
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            model: outputs.map(name => name ? desktop.outputLabel?.(name) ?? name : Language.text("Ana ekran (otomatik)"))
                            currentIndex: chosen
                            onActivated: index => {
                                desktop.movePanel(outputs[index])
                                currentIndex = Qt.binding(() => chosen)
                            }
                        }
                    }
                    CompactCheckBox { text: Language.text("Oturum açılışında çalıştır"); checked: desktop.startsAtLogin?.() ?? false
                        onToggled: if (!desktop.setStartsAtLogin(checked)) { checked = !checked; appearance.panel.report(Language.text("Başlangıç ayarı kaydedilemedi.")) } }
                    CompactCheckBox {
                        visible: !!appearance.panel.game
                        text: Language.text("Tam ekran oyunda oyun moduna geç")
                        checked: appearance.panel.game?.automatic ?? false
                        onToggled: appearance.panel.game.automatic = checked
                    }
                    CompactCheckBox {
                        objectName: "snapChoice"
                        visible: !!appearance.panel.snap
                        text: Language.text("Pencere yukarı sürüklenince yerleşim kutuları")
                        checked: appearance.panel.snap?.enabled ?? false
                        onToggled: appearance.panel.snap.enabled = checked
                    }
                    CompactCheckBox {
                        text: Language.text("Disk, bellek ve sıcaklık uyarıları")
                        checked: appearance.panel.systemWarnings
                        onToggled: appearance.panel.systemWarnings = checked
                    }
                    CompactCheckBox { text: Language.text("Hareketi azalt"); checked: appearance.panel.reducedMotion; onToggled: appearance.panel.reducedMotion = checked }
                    CompactCheckBox {
                        text: Language.text("Hafif görünüm")
                        checked: appearance.panel.lowEffects || appearance.panel.safeMode
                        enabled: !appearance.panel.safeMode
                        onToggled: appearance.panel.lowEffects = checked
                    }
                    CompactCheckBox { text: Language.text("Yazılımsal çizim (sonraki açılışta)"); checked: appearance.panel.softwareRendering; onToggled: appearance.panel.softwareRendering = checked }
                    RowLayout {
                        id: backups
                        visible: !!appearance.panel.backup
                        Layout.fillWidth: true
                        spacing: 6
                        property url chosen: ""
                        property string message: ""
                        PanelButton {
                            objectName: "backupCreate"
                            text: Language.text("Yedek al")
                            symbol: "download"
                            iconSize: 14
                            accent: appearance.panel.accent
                            onClicked: {
                                backups.chosen = ""
                                const file = String(appearance.panel.backup.create())
                                backups.message = file ? Language.text("Kaydedildi: Belgeler/%1").arg(decodeURIComponent(file).split("/").pop())
                                    : Language.text("Yedek alınamadı.")
                            }
                        }
                        PanelButton {
                            objectName: "backupChoose"
                            text: Language.text("Yedekten yükle…")
                            symbol: "folder"
                            iconSize: 14
                            accent: appearance.panel.accent
                            onClicked: backupDialog.open()
                        }
                        PanelButton {
                            objectName: "backupRestore"
                            visible: String(backups.chosen) !== ""
                            text: Language.text("Yükle ve yeniden başlat")
                            selected: true
                            accent: appearance.panel.accent
                            onClicked: {
                                if (appearance.panel.backup.restore(backups.chosen)) appearance.panel.backup.restart()
                                else { backups.chosen = ""; backups.message = Language.text("Yedek yüklenemedi. Hiçbir ayar değişmedi.") }
                            }
                        }
                    }
                    Text {
                        visible: text !== ""
                        Layout.fillWidth: true
                        text: backups.message
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        color: appearance.panel.muted
                        font { family: appearance.panel.typeface; pixelSize: 10 }
                    }
                    FileDialog {
                        id: backupDialog
                        title: Language.text("Prizma yedeğini seç")
                        fileMode: FileDialog.OpenFile
                        nameFilters: ["JSON (*.json)"]
                        onAccepted: appearance.considerBackup(selectedFile)
                    }
                    PanelButton {
                        objectName: "workspaceRulesButton"
                        text: Language.text("Ekran kuralları")
                        symbol: "layouts"
                        accent: appearance.panel.accent
                        onClicked: appearance.panel.toggle("rules")
                    }
                }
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
