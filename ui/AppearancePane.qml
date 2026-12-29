import QtQuick
import "."
import "Language.js" as Language
import "Themes.js" as Themes
import "LayoutProfiles.js" as Layouts
import "Tones.js" as Tones
import "SettingsSearch.js" as SettingsSearch
import "DockReadings.js" as DockReadings
import "ShortcutReport.js" as Shortcuts
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

ColumnLayout {
    id: appearance
    required property var panel
    spacing: Look.gap
    property var trial: null
    property int section: 0
    property bool naming: false
    // The many sliders stay folded until they are wanted.
    property bool fine: false
    onSectionChanged: {
        scroller.contentItem.contentY = 0
        if (section === 6 || section === 8) refreshShortcuts()
    }
    // Search is a navigation index, not a second copy of live controls.
    readonly property bool searchAllowed: !trial && !panel.safeMode && !panel.presentationMode && panel.tools?.clipboardPrivate !== true
    readonly property string query: searchAllowed ? SettingsSearch.normalize(finder.text) : ""
    readonly property var sectionNames: ["Görünüm", "Ada", "Alt bar", "Genel", "Pencereler", "Yakalama", "Konuşma", "Bildirimler", "Kısayollar", "Bize destek ol!"].map(Language.text)
    property int resultIndex: 0
    property var highlightedRow: null
    readonly property var settingsResults: query ? SettingsSearch.rank(searchCatalog(), finder.text) : []
    onQueryChanged: { scroller.contentItem.contentY = 0; resultIndex = 0; highlightedRow = null }
    onSearchAllowedChanged: if (!searchAllowed && finder) { finder.clear(); highlightedRow = null }
    Timer { id: highlightTimer; interval: 2200; onTriggered: appearance.highlightedRow = null }
    // Wait for the catalog grid to collapse and the comparison to acquire its
    // final geometry; reveal the import strip without hiding Add above it.
    Timer {
        id: catalogReveal
        interval: 60
        property var target: null
        onTriggered: {
            const row = target
            target = null
            if (!row || !row.visible || appearance.panel.presentationMode || appearance.panel.safeMode) return
            const y = row.mapToItem(body, 0, 0).y
            scroller.contentItem.contentY = Math.max(0, Math.min(y - 2 * Look.gap, Math.max(0, body.implicitHeight - scroller.availableHeight)))
        }
    }
    function searchEntry(index, label, group, target, supported) {
        return { sectionIndex: index, section: sectionNames[index], label, group, target, supported,
            aliases: Language.settingAliases(label), sectionAliases: Language.settingAliases(sectionNames[index]),
            groupAliases: Language.settingAliases(group) }
    }
    function searchCatalog() {
        if (!searchAllowed) return []
        // Only statically labelled controls derived from the actual settings tree.
        // Never read hint/words, text editors, option values or arbitrary child text.
        const entries = [searchEntry(0, Language.text("Yerleşim seçenekleri"), Language.text("Görünüm"), layoutGallery, appearance.panel.layoutSelectionAllowed),
            searchEntry(0, Language.text("Temalar"), Language.text("Tema"), themeGallery, true),
            searchEntry(0, Language.text("Topluluk temaları"), Language.text("Tema"), themePacks, true),
            searchEntry(0, Language.text("Köşe, cam, gölge ve kenar ayarları"), Language.text("Cam"), fineButton, true)]
        for (const part of Array.from(body.children)) {
            if (part.searchGroups === undefined || !part.open || !available(part.index)) continue
            for (const group of Array.from(part.searchGroups)) {
                if (group.searchRows === undefined) continue
                for (const row of Array.from(group.searchRows)) {
                    if (row.searchLabel === undefined || !row.offered || !row.enabled || row.searchable === false) continue
                    entries.push(searchEntry(part.index, row.searchLabel, group.title, row, true))
                }
            }
        }
        return entries
    }
    function clearSearch() {
        if (!finder.text) return false
        finder.clear()
        finder.forceActiveFocus()
        return true
    }
    function moveResult(step) {
        if (!settingsResults.length) return
        resultIndex = Math.max(0, Math.min(settingsResults.length-1, resultIndex + step))
        resultList.positionViewAtIndex(resultIndex, ListView.Contain)
    }
    function chooseResult(index) {
        if (!searchAllowed || index < 0 || index >= settingsResults.length) return
        const match = settingsResults[index]
        if (!available(match.sectionIndex) || !match.target || !match.target.enabled || match.target.offered === false) return
        const row = match.target
        finder.clear()
        section = match.sectionIndex
        highlightedRow = row
        highlightTimer.restart()
        // Layout settles after switching from results back to the real section.
        // A jump does not focus/activate any toggle, button or slider.
        Qt.callLater(function() { Qt.callLater(function() {
            if (appearance.highlightedRow !== row || !row.visible) return
            const y = row.mapToItem(body, 0, 0).y
            scroller.contentItem.contentY = Math.max(0, Math.min(y - Look.gap, Math.max(0, body.implicitHeight - scroller.availableHeight)))
        }) })
    }
    function plain(text) { return String(text ?? "").trim().toLowerCase().replace(/ı/g, "i").normalize("NFD").replace(/[\u0300-\u036f]/g, "") }
    function fits(text) { const words = plain(text); return query === "" || query.split(/\s+/).every(word => words.includes(word)) }
    function available(index) {
        return !(panel.islandOnly && index === 2) && !(panel.nativeShell && [4, 5, 6, 8].includes(index))
    }
    function shows(index) { return available(index) && query === "" && section === index }
    readonly property var speech: panel.dictation
    property var shortcutReport: ({})
    function refreshShortcuts() {
        shortcutReport = Shortcuts.summarize(desktop.shortcuts?.() ?? [])
    }
    function shortcutText(sequences) {
        return sequences.map(key => key.replace(/\bSpace\b/g, Language.text("Boşluk"))).join(" · ")
    }
    Component.onCompleted: {
        panel.session.refreshDevices?.()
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
            : Language.text("Bu dosya bir Prisma yedeği değil.")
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
            enabled: appearance.searchAllowed
            maximumLength: SettingsSearch.maxQuery
            placeholderText: Language.text("Ayarlarda ara")
            Accessible.name: placeholderText
            Keys.onEscapePressed: event => { if (text) clear(); else event.accepted = false }
            Keys.onPressed: event => {
                if (!appearance.query) return
                if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                    appearance.moveResult(event.key === Qt.Key_Down ? 1 : -1); event.accepted = true
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    appearance.chooseResult(appearance.resultIndex); event.accepted = true
                }
            }
        }
        PanelButton {
            objectName: "contextRulesShortcut"
            visible: !appearance.panel.safeMode && !appearance.panel.presentationMode
            enabled: !appearance.trial
            iconOnly: true; symbol: "spark"; iconSize: 15
            text: Language.text("Bağlam kuralları")
            hasIndicator: !!appearance.panel.contextProposal
            Layout.preferredWidth: 28; Layout.preferredHeight: 27
            accent: appearance.panel.accent
            onClicked: appearance.panel.toggle("rules", true)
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
                    [Language.text("Pencereler"), "layouts"], [Language.text("Yakalama"), "camera"], [Language.text("Konuşma"), "microphone"], [Language.text("Bildirimler"), "bell"], [Language.text("Kısayollar"), "editor"], [Language.text("Bize destek ol!"), "heart"]]
                Button {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property bool current: appearance.query === "" && appearance.section === index
                    objectName: "settingsSection" + index
                    visible: appearance.available(index)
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
                        radius: Look.corner(11)
                        color: entry.current ? Look.raised : entry.hovered ? Look.card : "transparent"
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
                            color: entry.current ? "#ffffff" : Look.soft
                            font { family: appearance.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
                        }
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }
        ListView {
            id: resultList
            objectName: "settingsSearchResults"
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: appearance.query !== ""
            clip: true
            spacing: 5
            model: appearance.settingsResults
            currentIndex: appearance.resultIndex
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: Button {
                id: result
                required property var modelData
                required property int index
                objectName: "settingsResult" + index
                width: ListView.view.width - 5
                height: 48
                padding: 8
                hoverEnabled: true
                Accessible.name: modelData.label + " · " + modelData.section + " · " + modelData.group
                onClicked: appearance.chooseResult(index)
                Keys.onReturnPressed: { appearance.chooseResult(index) }
                Keys.onEnterPressed: { appearance.chooseResult(index) }
                background: PanelCard {
                    hovered: result.hovered
                    focused: result.index === appearance.resultIndex || result.visualFocus
                    pressed: result.down
                }
                contentItem: RowLayout {
                    spacing: Look.gap
                    ColumnLayout {
                        spacing: 1
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: result.modelData.label
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: appearance.panel.ink
                            font { family: appearance.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: [result.modelData.section, result.modelData.group].filter(Boolean).join(" · ")
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: appearance.panel.muted
                            font { family: appearance.panel.typeface; pixelSize: Look.captionSize }
                        }
                    }
                    SymbolIcon { name: "forward"; ink: appearance.panel.muted; Layout.preferredWidth: 13; Layout.preferredHeight: 13 }
                }
            }
            Text {
                objectName: "settingsNothing"
                anchors.centerIn: parent
                visible: resultList.count === 0 && appearance.query !== ""
                width: Math.max(0, parent.width - 12)
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                text: Language.text("Böyle bir ayar yok.")
                color: Look.quiet
                font { family: appearance.panel.typeface; pixelSize: Look.bodySize }
            }
        }
        ScrollView {
            id: scroller
            visible: appearance.query === ""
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
                    spacing: Look.gap
                    ColumnLayout {
                        id: layoutGallery
                        objectName: "layoutGallery"
                        visible: !appearance.trial
                        enabled: appearance.panel.layoutSelectionAllowed
                        Layout.fillWidth: true
                        spacing: Look.gap
                        RowLayout {
                            Layout.fillWidth: true
                            Text { Layout.fillWidth: true; text: Language.text("Yerleşim seçenekleri"); color: Look.ink; font { family: Look.family; pixelSize: Look.type(15); weight: Font.DemiBold } }
                            Text { text: { const profile = Layouts.find(appearance.panel.effectiveLayoutProfile); return profile.reference || Language.text(profile.name) } color: appearance.panel.accent; font { family: Look.family; pixelSize: Look.captionSize } }
                        }
                        Text { Layout.fillWidth: true; text: Language.text("Tema renkleri ve cam görünümü değişmez."); color: Look.quiet; font { family: Look.family; pixelSize: Look.captionSize } wrapMode: Text.WordWrap }
                        Text {
                            objectName: "layoutAppliedDetail"
                            Layout.fillWidth: true
                            text: Language.text(Layouts.find(appearance.panel.effectiveLayoutProfile).detail)
                            color: Look.ink; font { family: Look.family; pixelSize: Look.captionSize }
                            wrapMode: Text.WordWrap
                        }
                        Text {
                            objectName: "layoutEntryHint"
                            Layout.fillWidth: true
                            readonly property string hint: Layouts.find(appearance.panel.effectiveLayoutProfile).entryHint ?? ""
                            visible: hint !== ""
                            text: Language.text("Nereden açılır?") + " " + Language.text(hint)
                            color: appearance.panel.accent
                            font { family: Look.family; pixelSize: Look.captionSize; weight: Font.Medium }
                            wrapMode: Text.WordWrap
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: appearance.panel.dockAutoHide
                            text: Language.text("Alt bar otomatik gizli; farkları görmek için alt kenara gel.")
                            color: Look.quiet; font { family: Look.family; pixelSize: Look.captionSize }
                            wrapMode: Text.WordWrap
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: !appearance.panel.layoutSelectionAllowed
                            text: Language.text("Yerleşim seçimi güvenli, özel veya sunum modunda kapalıdır.")
                            color: Look.quiet; font { family: Look.family; pixelSize: Look.captionSize }
                            wrapMode: Text.WordWrap
                        }
                        GridLayout {
                            Layout.fillWidth: true
                            columns: width >= 290 ? 3 : 2
                            uniformCellWidths: true
                            columnSpacing: Look.gap
                            rowSpacing: Look.gap
                            Repeater {
                                model: Layouts.profiles
                                Button {
                                    id: layoutTile
                                    required property var modelData
                                    readonly property string profileId: modelData.id
                                    readonly property bool chosen: appearance.panel.effectiveLayoutProfile === profileId
                                    readonly property bool side: profileId === "refract"
                                    readonly property bool clone: profileId === "clone"
                                    readonly property bool split: profileId === "smooth" || side || clone
                                    readonly property bool wide: profileId === "workspace"
                                    readonly property bool condensed: profileId === "compact"
                                    objectName: "layout-" + profileId
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    Layout.preferredWidth: 90
                                    Layout.preferredHeight: 91
                                    padding: 5
                                    hoverEnabled: true
                                    Accessible.name: (modelData.reference ? modelData.reference + ". " : "") + Language.text(modelData.name) + ". " + Language.text(modelData.detail)
                                    Accessible.checkable: true
                                    Accessible.checked: chosen
                                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                                    PanelToolTip { parent: layoutTile; visible: layoutTile.hovered; text: Language.text(layoutTile.modelData.detail) }
                                    onClicked: appearance.panel.selectLayout(profileId)
                                    background: Rectangle {
                                        radius: Look.corner(9)
                                        color: layoutTile.hovered ? Look.raised : Look.slab
                                        border { width: layoutTile.chosen || layoutTile.visualFocus ? 2 : 1; color: layoutTile.chosen || layoutTile.visualFocus ? appearance.panel.accent : Look.hairline }
                                    }
                                    contentItem: ColumnLayout {
                                        spacing: 2
                                        Rectangle {
                                            id: thumbnail
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            radius: Look.corner(6)
                                            color: Look.ground
                                            border { width: 1; color: Look.hairline }
                                            clip: true
                                            // Schematic, not a wallpaper/theme preview. Position and grouping
                                            // differ while every thumbnail uses the current palette.
                                            Rectangle {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                y: 2; width: parent.width * (layoutTile.condensed ? .32 : .43); height: 4; radius: 2
                                                color: Look.quiet
                                            }
                                            Rectangle {
                                                id: miniaturePanel
                                                x: layoutTile.side ? parent.width-width-3 : (parent.width-width)/2
                                                y: 8
                                                width: parent.width * (layoutTile.clone ? .70 : layoutTile.side ? .38 : layoutTile.wide ? .73 : layoutTile.condensed ? .46 : .58)
                                                height: parent.height * (layoutTile.side ? .56 : layoutTile.wide ? .59 : layoutTile.condensed ? .42 : .49)
                                                radius: Look.corner(6); color: Look.raised
                                                Rectangle {
                                                    visible: !layoutTile.clone
                                                    x: 3; y: 3; width: parent.width - 6; height: 3; radius: 1.5
                                                    color: Qt.alpha(appearance.panel.accent, .76)
                                                }
                                                Row {
                                                    visible: layoutTile.clone
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 3; spacing: 1
                                                    Repeater { model: 9; Rectangle { width: 3; height: 3; radius: 1; color: Look.quiet } }
                                                }
                                                GridLayout {
                                                    anchors { fill: parent; topMargin: 8; leftMargin: 3; rightMargin: 3; bottomMargin: 3 }
                                                    columns: layoutTile.side ? 1 : 2; columnSpacing: 2; rowSpacing: 2
                                                    Repeater {
                                                        model: layoutTile.wide || layoutTile.side || layoutTile.clone ? 4 : 2
                                                        Rectangle { Layout.fillWidth: true; Layout.fillHeight: true; radius: 2; color: Look.chip }
                                                    }
                                                }
                                            }
                                            Row {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                anchors.bottom: parent.bottom; anchors.bottomMargin: 3
                                                spacing: 3
                                                Rectangle {
                                                    width: thumbnail.width * (layoutTile.split ? .49 : layoutTile.condensed ? .55 : layoutTile.wide ? .82 : .69)
                                                    height: layoutTile.condensed ? 6 : 7; radius: 3; color: Look.chip
                                                    Row {
                                                        anchors.centerIn: parent; spacing: 2
                                                        Repeater { model: layoutTile.condensed ? 4 : 6; Rectangle { width: 3; height: 3; radius: 1; color: Look.quiet } }
                                                    }
                                                }
                                                Rectangle { visible: layoutTile.split; width: thumbnail.width * .23; height: 7; radius: 3; color: Look.chip }
                                            }
                                        }
                                        Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: layoutTile.modelData.reference || Language.text(layoutTile.modelData.name); color: layoutTile.chosen ? appearance.panel.accent : Look.ink; font { family: Look.family; pixelSize: Look.captionSize; weight: Font.Medium } elide: Text.ElideRight }
                                        Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; visible: !!layoutTile.modelData.reference; text: Language.text(layoutTile.modelData.name); color: Look.quiet; font { family: Look.family; pixelSize: Look.type(10) } elide: Text.ElideRight }
                                    }
                                }
                            }
                        }
                        RowLayout {
                            visible: appearance.panel.layoutOverridesPresent
                            Layout.fillWidth: true
                            Text { Layout.fillWidth: true; text: Language.text("Elle seçtiğin ayrıntılar korunur."); color: Look.quiet; font { family: Look.family; pixelSize: Look.captionSize } wrapMode: Text.WordWrap }
                            PanelButton {
                                objectName: "layoutDefaultsReset"
                                text: Language.text("Yerleşim varsayılanlarına dön")
                                tipText: Language.text("Yalnız yerleşim ayrıntılarını sıfırlar; tema ve ekrana özel ayarlar kalır.")
                                symbol: "refresh"; tipEnabled: true
                                onClicked: appearance.panel.resetLayoutOverrides()
                            }
                        }
                    }
                    Text {
                        visible: !appearance.trial
                        Layout.fillWidth: true
                        text: Language.text("Temalar")
                        color: Look.ink
                        font { family: Look.family; pixelSize: Look.type(15); weight: Font.DemiBold }
                    }
                    GridLayout {
                        id: themeGallery
                        visible: !appearance.trial
                        enabled: !appearance.panel.safeMode
                        Layout.fillWidth: true
                        objectName: "themeGallery"
                        columns: width >= 400 ? 4 : width >= 264 ? 3 : 2
                        columnSpacing: Look.gap
                        rowSpacing: Look.gap
                        uniformCellWidths: true
                        Repeater {
                            model: appearance.panel.availableThemes
                            Button {
                                id: themeTile
                                required property var modelData
                                readonly property bool chosen: Look.theme.id === modelData.id
                                objectName: "theme-" + modelData.id
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Layout.preferredWidth: Look.unit * 20
                                Layout.preferredHeight: Look.unit * 21
                                padding: 2
                                hoverEnabled: true
                                Accessible.name: Language.text("Tema") + ": " + Language.text(modelData.name) + ". " + Language.text(modelData.about)
                                Accessible.checkable: true
                                Accessible.checked: chosen
                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                // A second click takes back what was changed on top of the theme.
                                onClicked: if (!appearance.panel.wearsTheme(modelData)) appearance.panel.applyTheme(modelData)
                                PanelToolTip { parent: themeTile; visible: themeTile.hovered; text: Language.text(themeTile.modelData.about) }
                                background: Rectangle {
                                    radius: Look.corner(9)
                                    color: themeTile.modelData.ground
                                    readonly property color tileInk: Look.foregroundFor(color)
                                    border {
                                        width: themeTile.chosen || themeTile.visualFocus ? 2 : 1
                                        color: themeTile.visualFocus ? tileInk : themeTile.chosen ? appearance.panel.accent
                                            : Qt.alpha(tileInk, themeTile.hovered ? 0.55 : 0.23)
                                    }
                                }
                                contentItem: ThemePreview {
                                    theme: themeTile.modelData
                                    chosen: themeTile.chosen
                                    selectionColor: appearance.panel.accent
                                }
                            }
                        }
                    }
                    RowLayout {
                        // Only Klasik leaves its bright colour open; the others change theirs with the accent below.
                        visible: Look.theme.bright === "" || !!appearance.trial
                        Layout.fillWidth: true
                        spacing: 9
                        Text {
                            text: Language.text("Renk")
                            color: Look.quiet
                            font { family: appearance.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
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
                                        Behavior on width { NumberAnimation { duration: Look.time(110) } }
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
                            font { family: appearance.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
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
                                text: Language.text("Kendi temaların")
                                color: appearance.panel.ink
                                font { family: appearance.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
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
                        RowLayout {
                            Layout.fillWidth: true
                            PanelButton {
                                objectName: "copyThemeCode"
                                text: Language.text("Tema kodunu kopyala")
                                fontSize: 11
                                enabled: !appearance.panel.presentationMode && !!appearance.panel.clips
                                onClicked: appearance.panel.clips.copy("Prizma/1 " + JSON.stringify(appearance.panel.currentLook("")))
                            }
                            PanelTextField {
                                id: themeCode
                                objectName: "themeCode"
                                Layout.minimumWidth: 30
                                Layout.fillWidth: true
                                maximumLength: 4096
                                placeholderText: Language.text("Tema kodunu yapıştır")
                                readonly property var parsed: Themes.fromCode(text.trim(), appearance.panel.communityThemes)
                            }
                            PanelButton {
                                objectName: "wearThemeCode"
                                enabled: !!themeCode.parsed
                                text: Language.text("Uygula")
                                fontSize: 11
                                onClicked: { appearance.panel.applyTheme(themeCode.parsed); themeCode.clear() }
                            }
                        }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: appearance.panel.ownThemes
                                Row {
                                    id: themeChip
                                    required property var modelData
                                    required property int index
                                    readonly property bool own: true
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
                    ThemePacksPane {
                        id: themePacks
                        panel: appearance.panel
                        visible: !appearance.trial
                        enabled: !appearance.panel.safeMode
                        Layout.fillWidth: true
                        onCatalogPreviewSelected: anchor => { catalogReveal.target = anchor; catalogReveal.restart() }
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
                        spacing: Look.unit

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
                            font.pixelSize: Look.type(10)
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
                        id: fineButton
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
                        radius: Look.corner(11)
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
                                    font { family: appearance.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium }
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
                        title: Language.text("Tema")
                        Option { key: "themeIcons"; text: Language.text("Tema ada ikonlarını da değiştirsin"); hint: Language.text("Sekmelerin ikon stili; alt barınki sende kalır") }
                    }
                    Group {
                        title: Language.text("Renk ve yazı")
                        Option {
                            key: "wallpaperAccent"
                            text: Language.text("Duvar kâğıdını izle")
                            enabled: !appearance.panel.safeMode && (Look.wallpaperAvailable || checked)
                            hint: Language.text(!Look.wallpaperAvailable ? "Güvenilir duvar kâğıdı kaynağı doğrulanmadı"
                                : Look.accent ? "Özel vurgu öncelikli; geri alınca duvar kâğıdı izlenir"
                                : "Vurgu, doğrulanan tek ekranın duvar kâğıdından gelir")
                        }
                        Colour { key: "accent"; text: Language.text("Vurgu rengi"); hint: Language.text("Boşsa duvar kâğıdı veya tema rengi"); choices: ["#0a84ff", "#30d158", "#ff9f0a", "#ff453a", "#bf5af2", "#ff2d92", "#f0efea"] }
                        Colour { key: "ground"; text: Language.text("Zemin rengi"); hint: Language.text("Koyu kalır, yazılar okunsun diye"); choices: ["#000000", "#121214", "#0b1220", "#0d1a14", "#1a0f1f", "#1f140d", "#1c1c1e"] }
                        Line {
                            text: Language.text("Yazı tipi")
                            PanelComboBox {
                                id: fontChoice
                                objectName: "fontChoice"
                                readonly property var families: ["Inter Variable"].concat(Qt.fontFamilies().filter(name => name && name !== "Inter Variable"))
                                Layout.preferredWidth: 190
                                Accessible.name: Language.text("Yazı tipi")
                                model: families
                                currentIndex: Math.max(0, families.indexOf(Look.family))
                                onActivated: index => appearance.panel.customize("family", index ? families[index] : "")
                            }
                        }
                        Slide { key: "textSize"; text: Language.text("Yazı boyutu"); unit: "%" }
                    }
                    Group {
                        title: Language.text("Hareket")
                        Line {
                            text: Language.text("Hız profili")
                            hint: appearance.panel.motionDisabled ? Language.text("Hareket kapalı")
                                : Look.motionPace + "% · " + Language.text("Animasyon hızı")
                            words: Language.text("Yavaş Normal Hızlı")
                            SegmentRow {
                                Layout.preferredWidth: 224
                                implicitHeight: 32
                                color: Look.raised
                                enabled: !appearance.panel.motionDisabled
                                options: [{ value: "personal", name: "motion-personal", label: Language.text("Özel") },
                                    { value: "slow", name: "motion-slow", label: Language.text("Yavaş") },
                                    { value: "normal", name: "motion-normal", label: Language.text("Normal") },
                                    { value: "fast", name: "motion-fast", label: Language.text("Hızlı") }]
                                chosen: Look.get("motionPreset")
                                onPicked: value => appearance.panel.customize("motionPreset", value)
                            }
                        }
                        Slide {
                            key: "pace"; text: Language.text("Özel animasyon hızı"); unit: "%"; step: 5
                            hint: Language.text("Özel profilde kullanılır")
                            enabled: !appearance.panel.motionDisabled && Look.get("motionPreset") === "personal"
                        }
                    }
                    Group {
                        title: Language.text("Diğer sayfalar")
                        Link { objectName: "settingsPage-icons"; offered: !appearance.panel.nativeShell; text: Language.text("İkonlar"); hint: Language.text("İkon paketleri, tek tek değiştirme"); symbol: "picture"; onClicked: appearance.panel.openIcons("") }
                        Link { objectName: "settingsPage-wallpapers"; offered: !appearance.panel.nativeShell; text: Language.text("Duvar kâğıtları"); hint: Language.text("Canlı sahneler ve kilit ekranı da burada"); symbol: "sun"; onClicked: appearance.panel.toggle("wallpapers", true) }
                    }
                    Group {
                        title: Language.text("Rahatlık")
                        Toggle { offered: !appearance.panel.nativeShell; text: Language.text("Arka plan bulanıklığı"); hint: Language.text("Cam şeffaflığı %15 ve üstündeyken görünür"); checked: (appearance.panel.glassPreferences.blurBehind ?? 1) > 0; enabled: !appearance.panel.safeMode; onToggled: appearance.updateGlass("blurBehind", checked ? 1 : 0) }
                        Toggle { objectName: "reduceMotionToggle"; text: Language.text("Hareketi azalt"); hint: Language.text(Look.systemReducedMotion ? "Sistem hareketi azaltıyor" : "Açılma, büyüme ve zıplama animasyonları durur"); checked: appearance.panel.reducedMotion; onToggled: appearance.panel.reducedMotion = checked }
                        Toggle { text: Language.text("Hafif görünüm"); hint: Language.text("Işık, gölge ve bulanıklık kapanır, yavaş bilgisayar için"); checked: appearance.panel.lowEffects || appearance.panel.safeMode; enabled: !appearance.panel.safeMode; onToggled: appearance.panel.lowEffects = checked }
                        Toggle { objectName: "gameLightEffectsToggle"; offered: !!appearance.panel.game; text: Language.text("Oyunda hafif görünüm"); hint: Language.text("Oyun sırasında gölge, ışıma ve bulanıklığı geçici kapatır. Tema ve ayarlar korunur."); checked: appearance.panel.gameLightEffects; onToggled: appearance.panel.gameLightEffects = checked }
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
                                color: Look.raised
                                options: [{ value: "dashboard", name: "openDashboard", label: Language.text("Ana sayfa") }, { value: "today", name: "openToday", label: Language.text("Bugün") }, { value: "music", name: "openMusic", label: Language.text("Müzik") },
                                    { value: "last", name: "openLast", label: Language.text("Son sekme") }]
                                chosen: Look.get("homeDashboard") ? "dashboard" : appearance.panel.rememberTab ? "last" : appearance.panel.openMusic ? "music" : "today"
                                onPicked: value => { appearance.panel.customize("homeDashboard", value === "dashboard"); appearance.panel.rememberTab = value === "last"; appearance.panel.openMusic = value === "music" }
                            }
                        }
                    }
                    Group {
                        title: Language.text("Yer")
                        Toggle { objectName: "notchModeChoice"; offered: !appearance.panel.islandOnly; text: Language.text("Pencere üstteyken çentiğe dönüş"); hint: Language.text("Fareyi üst ortaya götürünce iner"); checked: appearance.panel.notchMode; onToggled: appearance.panel.notchMode = checked }
                        Toggle { offered: !appearance.panel.notchMode; text: Language.text("İnce ada"); checked: appearance.panel.slimWhenMaximized; onToggled: appearance.panel.slimWhenMaximized = checked }
                        Toggle { objectName: "reserveTopChoice"; offered: !appearance.panel.nativeShell; text: Language.text("Pencereler üst çubuğun altından başlasın"); checked: appearance.panel.reserveTop; onToggled: appearance.panel.reserveTop = checked }
                        Toggle { offered: !appearance.panel.nativeShell; text: Language.text("Her ekranda üst çubuk ve çentik"); checked: appearance.panel.notchOnAllOutputs; onToggled: appearance.panel.notchOnAllOutputs = checked }
                        Link { objectName: "settingsPage-widgets"; offered: !appearance.panel.islandOnly; text: Language.text("Widget düzeni"); hint: Language.text("Adanın iki yanında ne dursun"); symbol: "grid"; onClicked: appearance.panel.toggle("widgets", true) }
                        Link { objectName: "settingsPage-widgetPacks"; offered: appearance.panel.widgetPacksBlocked === false; text: Language.text("Widget paketleri"); hint: Language.text("Genel görünümde yerel metrik kartları"); symbol: "grid"; onClicked: appearance.panel.toggle("widgetPacks", true) }
                    }
                    Group {
                        title: Language.text("Bugün yerleşik kartları")
                        Repeater {
                            model: [["date","Takvim"],["focus","Odak sayacı"],["weather","Hava durumu"],["load","Sistem"]]
                            delegate: Toggle {
                                required property var modelData
                                objectName: "overviewCard-" + modelData[0]
                                text: Language.text(modelData[1])
                                words: Language.text("Bugün yerleşik kartları")
                                enabled: appearance.panel.overviewCardsEditable && appearance.panel.overviewHiddenCards !== null
                                checked: appearance.panel.overviewShownCards.includes(modelData[0])
                                Accessible.name: Language.text("Kartı göster") + ": " + text
                                onToggled: if (!appearance.panel.setOverviewCardShown(modelData[0], checked))
                                    checked = appearance.panel.overviewShownCards.includes(modelData[0])
                            }
                        }
                        Link {
                            objectName: "overviewCardsReset"
                            text: Language.text("Yerleşik kartları geri getir")
                            hint: Language.text("Yalnız Bugün görünümü; bildirimler ve diğer denetimler kalır.")
                            words: Language.text("Bugün yerleşik kartları")
                            symbol: "refresh"
                            enabled: appearance.panel.overviewCardsEditable && appearance.panel.overviewHiddenCardStore !== "[]"
                            onClicked: appearance.panel.resetOverviewCards()
                        }
                    }
                    Group {
                        title: Language.text("Hızlı ayarlar")
                        Pick {
                            key: "controlsLevelStyle"
                            text: Language.text("Seviye görünümü")
                            hint: Language.text("Yalnızca hızlı ayarlar sayfası")
                            room: 192
                            enabled: !appearance.panel.safeMode
                            options: [{ value: "theme", name: "controls-style-theme", label: Language.text("Tema") },
                                { value: "bars", name: "controls-style-bars", label: Language.text("Çubuk") },
                                { value: "rings", name: "controls-style-rings", label: Language.text("Halka") }]
                        }
                    }
                    Group {
                        title: Language.text("Müzik ve ses")
                        Line {
                            id: sourceSetting
                            text: Language.text("Medya kaynağı")
                            offered: !appearance.panel.presentationMode && typeof appearance.panel.session.selectMediaSource === "function"
                            readonly property var sources: offered ? Array.from(appearance.panel.session.mediaSources ?? []) : []
                            readonly property string selectedSource: offered ? String(appearance.panel.session.selectedMediaSource ?? "") : ""
                            readonly property bool missingSource: !!selectedSource && !sources.some(row => row.id === selectedSource)
                            PanelComboBox {
                                id: sourcePicker
                                objectName: "mediaSourcePicker"
                                Layout.preferredWidth: 190
                                model: [{id: "", label: Language.text("Otomatik kaynak")}].concat(sourceSetting.sources)
                                textRole: "label"; valueRole: "id"
                                currentIndex: sourceSetting.missingSource ? -1 : sourceSetting.selectedSource ? sourceSetting.sources.findIndex(row => row.id === sourceSetting.selectedSource) + 1 : 0
                                displayText: sourceSetting.missingSource ? Language.text("Seçili oynatıcı ayrıldı") : currentText
                                Accessible.name: Language.text("Medya kaynağı")
                                onActivated: index => {
                                    const chosen = sourcePicker.model[index]
                                    if (chosen && sourceSetting.offered && !appearance.trial)
                                        appearance.panel.session.selectMediaSource(chosen.id)
                                }
                            }
                        }
                        Toggle { objectName: "replaceOsdChoice"; offered: !!appearance.panel.osd; text: Language.text("Ses ve parlaklık KDE kutusu yerine adada"); checked: appearance.panel.osd?.replacesDesktop ?? false; onToggled: appearance.panel.osd.replacesDesktop = checked }
                        Slide { key: "trackRest"; text: Language.text("Şarkı kartları arasında bekleme"); unit: Language.text(" sn"); step: 10; hint: Language.text("Yeni şarkı bu süre dolmadan kart açmaz") }
                        Toggle { text: Language.text("Işıma çalan şarkının kapağına uysun"); checked: appearance.panel.coverGlow; onToggled: appearance.panel.coverGlow = checked }
                        Toggle { objectName: "coverBackdropSetting"; text: Language.text("Müzik sayfasında kapak renkleri"); checked: appearance.panel.coverBackdrop; onToggled: appearance.panel.coverBackdrop = checked }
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
                    Group {
                        title: Language.text("Sekmeler")
                        Option {
                            key: "compactNavigation"
                            text: Language.text("Kompakt gezinme")
                            hint: Language.text("İlk sekmeler ve açık sayfa; diğerleri menüde")
                        }
                        Line {
                            id: tabLine
                            property string chosen: "activity"
                            readonly property bool away: Look.list("tabsHidden").includes(chosen)
                            text: Language.text("Sekmeler")
                            hint: appearance.panel.allTabs.find(tab => tab.mode === chosen)?.name ?? ""
                            words: appearance.panel.allTabs.map(tab => tab.name).join(" ")
                            PanelButton { objectName: "tabLeft"; Layout.preferredWidth: 30; Layout.preferredHeight: 28; iconOnly: true; symbol: "back"; iconSize: 12; text: Language.text("Sola al"); onClicked: appearance.panel.moveTab(tabLine.chosen, -1) }
                            PanelButton { objectName: "tabRight"; Layout.preferredWidth: 30; Layout.preferredHeight: 28; iconOnly: true; symbol: "forward"; iconSize: 12; text: Language.text("Sağa al"); onClicked: appearance.panel.moveTab(tabLine.chosen, 1) }
                            PanelButton { objectName: "tabHide"; Layout.preferredHeight: 28; fontSize: 11; ground: Look.raised; text: tabLine.away ? Language.text("Göster") : Language.text("Gizle"); onClicked: appearance.panel.customizeEntry("tabsHidden", tabLine.chosen, !tabLine.away) }
                        }
                        Flow {
                            readonly property bool wanted: tabLine.wanted
                            visible: wanted
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.preferredWidth: 0
                            Layout.bottomMargin: 6
                            spacing: 3
                            Repeater {
                                model: appearance.panel.orderedTabs
                                PanelButton {
                                    required property var modelData
                                    objectName: "tabPick-" + modelData.mode
                                    width: 32; height: 30
                                    iconOnly: true; quiet: false; iconSize: 16
                                    ground: Look.raised
                                    symbol: modelData.glyph
                                    text: modelData.name
                                    opacity: Look.list("tabsHidden").includes(modelData.mode) ? 0.35 : 1
                                    selected: tabLine.chosen === modelData.mode
                                    onClicked: tabLine.chosen = modelData.mode
                                }
                            }
                        }
                        Link {
                            objectName: "resetNavigationOrder"
                            offered: !appearance.panel.safeMode && !appearance.panel.presentationMode
                                && (appearance.panel.customized.tabOrder !== undefined || appearance.panel.customized.tabsHidden !== undefined)
                            text: Language.text("Varsayılan düzen")
                            hint: Language.text("Yalnızca sekme sırası ve görünürlüğü")
                            symbol: "refresh"
                            onClicked: appearance.panel.resetNavigationOrder()
                        }
                    }
                    Group {
                        title: Language.text("Saat ve sakin hal")
                        Pick { key: "idle"; text: Language.text("Boştayken görünen"); room: 236; options: [{ value: "clock", name: "pick-idle-clock", label: Language.text("Saat") }, { value: "date", name: "pick-idle-date", label: Language.text("Tarih") }, { value: "weather", name: "pick-idle-weather", label: Language.text("Hava") }, { value: "heat", name: "pick-idle-heat", label: Language.text("Isı") }] }
                        Option { key: "clock12"; text: Language.text("12 saatlik gösterim") }
                        Option { key: "clockSeconds"; text: Language.text("Saniyeler") }
                    }
                    Group {
                        title: Language.text("Davranış ve ölçü")
                        Slide { key: "pageSize"; text: Language.text("Sayfa boyutu"); unit: "%" }
                        Slide { key: "peekDelay"; text: Language.text("İnmeden önce bekleme"); unit: " ms"; step: 10 }
                        Slide { key: "leaveDelay"; text: Language.text("Fare çekilince bekleme"); unit: " ms"; step: 20 }
                        Option { key: "islandAlerts"; text: Language.text("Bildirimleri adada göster"); hint: Language.text("Giriş kodlarını tıklayarak kopyala") }
                        Slide { key: "messages"; text: Language.text("Mesajların kalma süresi"); unit: "%"; step: 10 }
                        Option { key: "lip"; text: Language.text("Gizliyken üstteki saat") }
                        Slide { key: "lipWidth"; text: Language.text("Gizli saatin genişliği"); unit: " px" }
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
                                enabled: !appearance.panel.safeMode
                                value: appearance.panel.safeMode ? 80 : appearance.panel.dockSize
                                Accessible.name: Language.text("Alt bar boyutu")
                                onMoved: if (!appearance.panel.safeMode) appearance.panel.dockSize = value
                            }
                            Text { Layout.preferredWidth: 36; horizontalAlignment: Text.AlignRight; text: (appearance.panel.safeMode ? 80 : appearance.panel.dockSize) + "%"; color: (Look.light ? Look.ink : "#d5d5d9"); font { family: appearance.panel.typeface; pixelSize: Look.captionSize } }
                        }
                        Toggle { objectName: "dockAlwaysHide"; text: Language.text("Alt barı otomatik gizle"); hint: Language.text("Fareyi alt kenara götürünce döner"); checked: appearance.panel.dockAlwaysHide; onToggled: appearance.panel.dockAlwaysHide = checked }
                        Toggle { objectName: "dockAutoHide"; enabled: !appearance.panel.dockAlwaysHide; text: Language.text("Pencere üstüne gelince alt bar gizlensin"); hint: Language.text("Fareyi alt kenara götürünce döner"); checked: appearance.panel.dockAutoHide; onToggled: appearance.panel.dockAutoHide = checked }
                        Toggle { text: Language.text("Her ekranda ayrı alt bar"); checked: appearance.panel.dockOnAllOutputs; onToggled: appearance.panel.dockOnAllOutputs = checked }
                        Option { key: "dockAllWindows"; offered: appearance.panel.dockOnAllOutputs; text: Language.text("Her alt barda tüm açık pencereler")
                            hint: Language.text("Kapalıyken yalnız o ekrandakiler görünür; sabitlenen uygulamalar her zaman ortak") }

                    }
                    Group {
                        title: Language.text("Ekrana özel görünüm")
                        DockOutputSettings {
                            panel: appearance.panel
                            wanted: appearance.fits(Language.text("Ekrana özel görünüm ekran çıkışı monitör boyut ikon aralığı alt bar"))
                                || appearance.fits(Language.text("Ekrana özel grup sırası"))
                                || appearance.fits(Language.text("Ekrana özel hizalama"))
                                || appearance.fits(Language.text("Ekrana özel kenar"))
                                || appearance.fits(Language.text("Ekrana özel alt bar görünürlüğü"))
                            Layout.fillWidth: true
                        }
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
                        title: Language.text("Alt bar bilgileri")
                        Toggle { text: Language.text("Alt barda bilgiler"); hint: Language.text("Yer kaldıkça görünürler; Shift ile sürükleyerek sırala"); checked: appearance.panel.dockStatus; onToggled: appearance.panel.dockStatus = checked }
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
                                    ground: Look.raised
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
                                    ground: Look.raised
                                    text: modelData || Language.text("En çok kalan")
                                    accent: appearance.panel.accent
                                    selected: appearance.panel.dockLimitSource === modelData
                                    onClicked: appearance.panel.dockLimitSource = modelData
                                }
                            }
                        }
                    }
                    Group {
                        title: Language.text("Ölçüler")
                        Pick { key: "dockPlace"; text: Language.text("Genel hizalama"); room: 200; options: [{ value: "left", name: "pick-dockPlace-left", label: Language.text("Sol") }, { value: "centre", name: "pick-dockPlace-centre", label: Language.text("Orta") }, { value: "right", name: "pick-dockPlace-right", label: Language.text("Sağ") }] }
                        Slide { key: "dockIcon"; text: Language.text("İkon boyutu"); unit: "" }
                        Slide { key: "dockGap"; text: Language.text("İkon aralığı"); unit: " px" }
                        Slide { key: "dockRadius"; text: Language.text("Köşe yuvarlaklığı"); unit: " px" }
                        Slide { key: "dockBottom"; text: Language.text("Kenardan boşluk"); unit: " px" }
                        Slide { key: "dockOpacity"; text: Language.text("Zemin doluluğu"); unit: "%"; hint: Language.text("0 olunca yalnız ikonlar kalır") }
                        Slide { key: "dockGrow"; text: Language.text("Büyüme miktarı"); unit: "%" }
                        Slide { key: "previewDelay"; text: Language.text("Önizleme beklemesi"); unit: " ms"; step: 20 }
                    }
                    Group {
                        title: Language.text("Parçalar")
                        Option { key: "dockApps"; text: Language.text("Uygulamalar düğmesi") }
                        Option { key: "dockProjects"; text: Language.text("Projeler düğmesi") }
                        Option { key: "middleClose"; text: Language.text("Orta tıkla uygulama pencerelerini kapat"); hint: Language.text("Kapalıyken yeni pencere ister") }
                        Option { key: "dockTop"; text: Language.text("Genel: bar üst kenarda"); hint: Language.text("Üst adanın altında açılır") }
                        Option { key: "dockIslands"; text: Language.text("Uygulamalar ve durum ayrı adalarda"); offered: appearance.panel.dockStatus }
                        Pick { key: "dockReadingSide"; text: Language.text("Bilgi adalarının konumu"); room: 152; offered: appearance.panel.dockStatus && !DockReadings.validGroupOrder(Look.get("dockGroupOrder"))
                            options: [{ value: "left", name: "pick-dockReadingSide-left", label: Language.text("Sol") }, { value: "right", name: "pick-dockReadingSide-right", label: Language.text("Sağ") }] }

                        DockGroupOrderEditor {
                            readonly property bool searchable: true
                            readonly property string searchLabel: Language.text("Alt bar grup sırası")
                            readonly property bool wanted: appearance.panel.dockStatus
                                && appearance.fits(Language.text("Alt bar grup sırası uygulamalar durum bildirim alanı saat"))
                            visible: wanted
                            objectPrefix: "dockGroup"
                            order: DockReadings.groupOrder(Look.get("dockGroupOrder"), Look.get("dockReadingSide"))
                            heading: Language.text("Alt bar grup sırası")
                            hint: Language.text("Dar ekranda eski düzen; yer yoksa bilgiler gizlenir")
                            customized: DockReadings.validGroupOrder(Look.get("dockGroupOrder"))
                            editable: !appearance.panel.safeMode && !appearance.panel.presentationMode
                            onOrderEdited: value => appearance.panel.customize("dockGroupOrder", value)
                            onResetRequested: appearance.panel.customize("dockGroupOrder", "")
                        }

                        Option { key: "dockLines"; text: Language.text("Ayırıcı çizgiler") }
                        Option { key: "dockHop"; text: Language.text("Açılan uygulama zıplasın") }
                        Option { key: "dockDate"; text: Language.text("Saatin altında tarih") }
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
                        Toggle {
                            objectName: "rememberScreens"
                            offered: !appearance.panel.islandOnly && appearance.panel.layouts?.rememberScreens !== undefined
                                && appearance.panel.layouts?.rememberScreensSupported !== false
                            text: Language.text("Son ekranı hatırla")
                            hint: Language.text("Uygulamaları kapandıkları ekranda aç")
                            checked: appearance.panel.layouts?.rememberScreens ?? false
                            onToggled: appearance.panel.layouts.rememberScreens = checked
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
                        Toggle { offered: !appearance.panel.nativeShell || desktop.loginSupported?.() === true; text: Language.text("Oturum açılışında çalıştır"); checked: desktop.startsAtLogin?.() ?? false
                            onToggled: if (!desktop.setStartsAtLogin(checked)) { checked = !checked; appearance.panel.report(Language.text("Başlangıç ayarı kaydedilemedi.")) } }
                        Toggle { text: Language.text("Yazılımsal çizim (sonraki açılışta)"); hint: Language.text("Yalnız ekranda bozulma varsa aç"); checked: appearance.panel.softwareRendering; onToggled: appearance.panel.softwareRendering = checked }
                    }
                    Group {
                        id: localAgentGroup
                        title: Language.text("Yerel ajan önizlemesi (MCP)")
                        readonly property string bridgeCommand: appearance.panel.agentControl?.command ?? ""
                        readonly property string socketPath: appearance.panel.agentControl?.socketPath ?? ""
                        readonly property string copyValue: bridgeCommand || socketPath
                        Toggle {
                            objectName: "localAgentToggle"
                            text: Language.text("Bu oturumda ajan önizlemesine izin ver")
                            hint: Language.text("Tema, Bugün, dock saati ve dosya kuralı önerisi · Otomatik uygulama yok")
                            enabled: appearance.panel.agentControl?.supported === true && appearance.panel.agentControl?.blocked !== true && !appearance.panel.mirror
                            checked: appearance.panel.agentControl?.enabled === true
                            onToggled: {
                                if (checked) appearance.panel.agentControl?.enable()
                                else appearance.panel.agentControl?.disable()
                                checked = Qt.binding(() => appearance.panel.agentControl?.enabled === true)
                            }
                        }
                        Line {
                            searchable: false
                            text: ({ ready: Language.text("Yerel bağlantı açık"), blocked: Language.text("Özel modda kapalı"),
                                unavailable: Language.text("Yerel bağlantı başlatılamadı"), unsupported: Language.text("Bu ortamda desteklenmiyor") })[appearance.panel.agentControl?.status]
                                ?? Language.text(appearance.panel.agentControl ? "Yerel bağlantı kapalı" : "Bu ortamda desteklenmiyor")
                            hint: Language.text("Kapatınca veya özel/sunum modunda izin sıfırlanır")
                            PanelButton {
                                objectName: "localAgentCopy"
                                visible: appearance.panel.agentControl?.enabled === true && localAgentGroup.copyValue !== ""
                                enabled: !!appearance.panel.clips && appearance.panel.agentControl?.blocked !== true
                                text: Language.text(localAgentGroup.bridgeCommand ? "Komutu kopyala" : "Soket yolunu kopyala")
                                iconOnly: true
                                symbol: "clipboard"
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 28
                                onClicked: appearance.panel.clips.copy(localAgentGroup.copyValue)
                            }
                        }
                        Line {
                            objectName: "localAgentBridgeStatus"
                            readonly property string bridgeStatus: appearance.panel.agentControl?.bridgeStatus ?? ""
                            offered: bridgeStatus === "missing-node" || bridgeStatus === "missing-helper"
                            text: Language.text(bridgeStatus === "missing-node" ? "Node.js bulunamadı" : "Kurulu MCP yardımcısı bulunamadı")
                            hint: Language.text(bridgeStatus === "missing-node" ? "Node.js 18+ ile köprü kullanılabilir." : "Geliştirici betiği için soket yolunu kopyala.")
                        }
                        Text {
                            readonly property bool wanted: appearance.panel.agentControl?.enabled === true && localAgentGroup.copyValue !== ""
                                && appearance.fits("MCP " + Language.text("Komutu kopyala") + " " + Language.text("Soket yolunu kopyala"))
                            objectName: "localAgentCommand"
                            Layout.fillWidth: true
                            visible: wanted
                            text: localAgentGroup.copyValue
                            textFormat: Text.PlainText
                            wrapMode: Text.WrapAnywhere
                            color: appearance.panel.muted
                            font { family: "monospace"; pixelSize: Look.captionSize }
                        }
                    }
                    CapabilitiesPane {
                        panel: appearance.panel
                        wanted: appearance.fits(Language.text("Platform desteği") + " " + Language.text("Entegrasyonlar"))
                        visible: wanted
                        Layout.fillWidth: true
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
                                ground: Look.raised
                                text: Language.text("Yedek al")
                                onClicked: {
                                    backups.chosen = ""
                                    const file = String(appearance.panel.backup.create())
                                    backups.message = file ? Language.text("Kaydedildi: Belgeler/%1").arg(decodeURIComponent(file).split("/").pop())
                                        : Language.text("Yedek alınamadı.")
                                }
                            }
                            PanelButton { objectName: "backupChoose"; Layout.preferredHeight: 28; fontSize: 11; ground: Look.raised; text: Language.text("Yükle…"); onClicked: backupDialog.open() }
                        }
                        Text {
                            readonly property bool wanted: text !== "" && appearance.query === ""
                            visible: wanted
                            Layout.fillWidth: true
                            Layout.bottomMargin: 6
                            text: backups.message
                            textFormat: Text.PlainText
                            wrapMode: Text.WordWrap
                            color: (Look.light ? Look.ink : "#d5d5d9")
                            font { family: appearance.panel.typeface; pixelSize: Look.captionSize }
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
                        Line {
                            id: resetLine
                            property bool certain: false
                            readonly property int count: Object.keys(appearance.panel.customized).length
                            text: Language.text("Özelleştirmeleri sıfırla")
                            hint: count ? Language.text("%1 değer değiştirilmiş").arg(count) : Language.text("Hepsi ilk halinde")
                            Timer { running: resetLine.certain; interval: 5000; onTriggered: resetLine.certain = false }
                            PanelButton {
                                objectName: "customReset"
                                Layout.preferredHeight: 28
                                fontSize: 11
                                ground: Look.raised
                                enabled: resetLine.count > 0
                                text: resetLine.certain ? Language.text("Emin misin?") : Language.text("Sıfırla")
                                onClicked: { if (resetLine.certain) appearance.panel.custom = "{}"; resetLine.certain = !resetLine.certain }
                            }
                        }
                        Link { offered: !!appearance.panel.disk; text: Language.text("Disk temizliği"); hint: Language.text("Büyük dosyalar, eski indirilenler, çöp"); symbol: "trash"; onClicked: appearance.panel.toggle("disk", true) }
                        Link { offered: appearance.panel.updates?.available === true; text: Language.text("Güncellemeler"); hint: Language.text("%1 güncelleme bekliyor").arg(appearance.panel.updates?.count ?? 0); symbol: "refresh"; onClicked: appearance.panel.toggle("updates", true) }
                        Link { offered: appearance.panel.nativeShell; text: Language.text("Prisma'dan çık"); symbol: "power"; onClicked: appearance.panel.requestQuit() }
                        Link { objectName: "showTour"; offered: !appearance.panel.nativeShell; text: Language.text("Tanıtımı göster"); symbol: "spark"; onClicked: appearance.panel.mode = "tour" }
                    }
                }
                Section {
                    index: 4
                    Group {
                        title: Language.text("Pencereler")
                        Toggle { objectName: "snapChoice"; offered: !!appearance.panel.snap; text: Language.text("Yerleşim kutuları"); hint: Language.text("Pencereyi ekranın üst ortasına sürükleyince çıkar"); checked: appearance.panel.snap?.enabled ?? false; onToggled: appearance.panel.snap.enabled = checked }
                        Flow {
                            readonly property bool wanted: appearance.panel.snap?.enabled === true && appearance.fits(Language.text("Yerleşim kutuları"))
                            visible: wanted
                            Layout.fillWidth: true
                            Layout.topMargin: 3
                            Layout.bottomMargin: 6
                            spacing: 6
                            Repeater {
                                model: [[[0, 0, 0.5, 1], [0.5, 0, 0.5, 1]], [[0, 0, 0.66, 1], [0.66, 0, 0.34, 1]], [[0, 0, 0.33, 1], [0.33, 0, 0.34, 1], [0.67, 0, 0.33, 1]],
                                    [[0, 0, 0.5, 1], [0.5, 0, 0.5, 0.5], [0.5, 0.5, 0.5, 0.5]], [[0, 0, 0.5, 0.5], [0.5, 0, 0.5, 0.5], [0, 0.5, 0.5, 0.5], [0.5, 0.5, 0.5, 0.5]]]
                                Button {
                                    id: layoutPick
                                    required property var modelData
                                    required property int index
                                    readonly property bool shown: !Look.list("snapHidden").includes(String(index))
                                    objectName: "snapLayout" + index
                                    width: 58; height: 38
                                    padding: 5
                                    hoverEnabled: true
                                    Accessible.name: Language.text("Yerleşim kutuları") + " " + (index + 1)
                                    Accessible.checkable: true
                                    Accessible.checked: shown
                                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                                    onClicked: if (!shown || Look.list("snapHidden").length < 4) appearance.panel.customizeEntry("snapHidden", index, shown)
                                    background: Rectangle { radius: Look.corner(10); color: layoutPick.hovered ? Look.chip : Look.raised; border { width: layoutPick.shown ? 1.5 : 0; color: "#f0efea" } }
                                    contentItem: Item {
                                        opacity: layoutPick.shown ? 1 : 0.35
                                        Repeater {
                                            model: layoutPick.modelData
                                            Rectangle { required property var modelData; x: modelData[0] * parent.width + 1; y: modelData[1] * parent.height + 1; width: modelData[2] * parent.width - 2; height: modelData[3] * parent.height - 2; radius: 3; color: Look.soft }
                                        }
                                    }
                                }
                            }
                        }
                        Slide { key: "snapGap"; offered: appearance.panel.snap?.enabled === true; text: Language.text("Pencereler arası boşluk"); unit: " px" }
                        Toggle {
                            objectName: "switcherChoice"
                            readonly property var source: typeof prizmaSwitcher === "undefined" ? null : prizmaSwitcher
                            offered: !!source
                            text: Language.text("Alt+Tab Prisma görünümünde")
                            hint: Language.text("Pencereler canlı önizlemeyle görünür")
                            checked: source?.enabled ?? false
                            onToggled: source.enabled = checked
                        }
                        Toggle { offered: !!appearance.panel.game; text: Language.text("Tam ekran oyunda oyun moduna geç"); hint: Language.text("Bildirimler bekler, animasyonlar durur"); checked: appearance.panel.game?.automatic ?? false; onToggled: appearance.panel.game.automatic = checked }
                    }
                    Group {
                        title: Language.text("Düzenler")
                        Link { objectName: "settingsPage-profiles"; text: Language.text("Profiller"); hint: Language.text("Pencere düzenini kaydet, tek tıkla geri getir"); symbol: "layouts"; onClicked: appearance.panel.toggle("profiles", true) }
                        Link { objectName: "workspaceRulesButton"; text: Language.text("Ekran ve bağlam kuralları"); hint: Language.text("Ekran düzeni ve isteğe bağlı öneriler"); symbol: "windows"; onClicked: appearance.panel.toggle("rules", true) }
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
                        Pick { key: "recordFps"; text: Language.text("Saniyedeki kare"); room: 170; options: [{ value: 30, name: "pick-recordFps-30", label: "30" }, { value: 60, name: "pick-recordFps-60", label: "60" }, { value: 120, name: "pick-recordFps-120", label: "120" }] }
                        Pick { key: "recordQuality"; text: Language.text("Kalite"); room: 230; options: [{ value: "medium", name: "pick-recordQuality-medium", label: Language.text("Orta") }, { value: "high", name: "pick-recordQuality-high", label: Language.text("İyi") }, { value: "very_high", name: "pick-recordQuality-very_high", label: Language.text("Yüksek") }, { value: "ultra", name: "pick-recordQuality-ultra", label: Language.text("En iyi") }] }
                        Line {
                            text: Language.text("Kayıt klasörü")
                            hint: Look.get("recordFolder") || Language.text("Videolar/Screencasts")
                            PanelButton { visible: Look.get("recordFolder") !== ""; Layout.preferredWidth: 28; Layout.preferredHeight: 28; iconOnly: true; symbol: "undo"; iconSize: 13; text: Language.text("Eski haline getir"); onClicked: appearance.panel.customize("recordFolder", "") }
                            PanelButton { Layout.preferredHeight: 28; fontSize: 11; ground: Look.raised; text: Language.text("Seç…"); onClicked: appearance.panel.pickRecordFolder() }
                        }
                    }
                    Group {
                        title: Language.text("Son saniyeler")
                        Line {
                            text: Language.text("Son anı kaydet")
                            hint: appearance.panel.momentLastResult || appearance.panel.momentStatus
                            PanelButton {
                                objectName: "settingsMomentSave"
                                Layout.preferredHeight: 30
                                enabled: appearance.panel.canSaveMoment
                                text: Language.text("Kaydet")
                                onClicked: appearance.panel.saveMoment()
                            }
                        }
                        Link {
                            objectName: "settingsMomentShortcut"
                            offered: typeof desktop.openShortcutSettings === "function"
                            text: Language.text("Kısayolları değiştir")
                            hint: Language.text("Son anı kaydet")
                            symbol: "gear"
                            onClicked: appearance.section = 8
                        }
                        Line {
                            text: Language.text("Son anı sakla")
                            hint: Language.text("Yalnız bellekte durur")
                            SegmentRow {
                                enabled: appearance.panel.recorder?.available === true && !appearance.panel.momentBlocked
                                Layout.preferredWidth: 200
                                implicitHeight: 32
                                color: Look.raised
                                options: [{ value: "off", name: "settingsMoment-off", label: Language.text("Kapalı") }, { value: "games", name: "settingsMoment-games", label: Language.text("Oyunda") }, { value: "always", name: "settingsMoment-always", label: Language.text("Hep") }]
                                chosen: appearance.panel.momentMode
                                onPicked: value => appearance.panel.momentMode = value
                            }
                        }
                        Line {
                            offered: appearance.panel.momentMode !== "off"
                            text: Language.text("Ne kadarı saklansın")
                            SegmentRow {
                                enabled: appearance.panel.recorder?.available === true && !appearance.panel.momentBlocked
                                Layout.preferredWidth: 200
                                implicitHeight: 32
                                color: Look.raised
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
                    Group {
                        title: Language.text("GIF")
                        Slide { key: "gifSeconds"; text: Language.text("En uzun süre"); unit: " sn" }
                        Slide { key: "gifFps"; text: Language.text("GIF kare hızı"); unit: "" }
                        Slide { key: "gifWidth"; text: Language.text("En çok genişlik"); unit: " px"; hint: Language.text("Büyüdükçe dosya da büyür"); step: 20 }
                    }
                    Group {
                        title: Language.text("Yakalama sayfasındaki düğmeler")
                        Flow {
                            readonly property bool wanted: appearance.fits(Language.text("Yakalama sayfasındaki düğmeler"))
                            visible: wanted
                            Layout.fillWidth: true
                            Layout.topMargin: 3
                            Layout.bottomMargin: 6
                            spacing: 5
                            Repeater {
                                model: appearance.panel.deckCatalog.filter(entry => entry[0] !== "dictate" || appearance.speech?.ready === true)
                                PanelButton {
                                    required property var modelData
                                    objectName: "deckPart-" + modelData[0]
                                    height: 26
                                    fontSize: 11
                                    ground: Look.raised
                                    text: modelData[1]
                                    selected: !Look.list("deckHidden").includes(modelData[0])
                                    Accessible.checkable: true
                                    Accessible.checked: selected
                                    onClicked: appearance.panel.customizeEntry("deckHidden", modelData[0], selected)
                                }
                            }
                        }
                    }
                }
                Section {
                    index: 6
                    Group {
                        title: Language.text("Konuşarak yazma")
                        Text {
                            objectName: "speechShortcutHint"
                            readonly property bool wanted: appearance.fits(text)
                            visible: wanted
                            Layout.fillWidth: true
                            Layout.topMargin: 5
                            Layout.bottomMargin: 6
                            wrapMode: Text.WordWrap
                            text: !appearance.speech?.available ? Language.text("Konuşma tanıma programı yok. whisper-cpp paketini kurarsan burası açılır.")
                                : appearance.speech.ready ? Language.text("%1 ile başla, konuş, aynı kısayolla bitir. Söylediğin, yazdığın yere gelir. Ses bilgisayarından çıkmaz.").arg(appearance.shortcutText(appearance.shortcutReport["dictate"]?.sequences ?? []) || "Meta+Shift+" + Language.text("Boşluk"))
                                : Language.text("İsteğe bağlı. Kullanmak için bir dil modeli indir. İndirmezsen hiçbir yerde görünmez.")
                            color: (Look.light ? Look.ink : "#d5d5d9")
                            lineHeight: 1.15
                            font { family: appearance.panel.typeface; pixelSize: Look.bodySize }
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
                                    ground: Look.raised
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
                                    ground: Look.raised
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
                        Toggle { objectName: "autoCoolChoice"; offered: Array.from(appearance.panel.session.devices?.powerProfiles ?? []).includes("power-saver"); text: Language.text("Otomatik serinletme"); hint: Language.text("Sınır aşılırsa Tasarruf'a geçer, soğuyunca döner"); words: Language.text("Sıcaklık"); checked: appearance.panel.autoCool; onToggled: appearance.panel.autoCool = checked }
                        Toggle { text: Language.text("Disk, bellek ve sıcaklık uyarıları"); hint: Language.text("Disk ya da bellek dolunca, işlemci çok ısınınca"); checked: appearance.panel.systemWarnings; onToggled: appearance.panel.systemWarnings = checked }
                        Link { offered: !!appearance.panel.timeLimits; text: Language.text("Süre sınırları"); hint: Language.text("Site ve uygulamalar için günlük süre"); symbol: "timer"; onClicked: appearance.panel.toggle("limits", true) }
                        Toggle { offered: !!appearance.panel.dayLog; text: Language.text("Süre tut"); hint: Language.text("Gün özeti için, yalnız bu bilgisayarda, yedi gün"); checked: appearance.panel.dayLog?.enabled ?? false; onToggled: appearance.panel.dayLog.enabled = checked }
                    }
                    Group {
                        title: Language.text("Yapay zekâ ve işler")
                        Toggle { objectName: "answerApprovalsChoice"; offered: !!appearance.panel.approvalSource; text: Language.text("Claude’un izin isteklerini adada cevapla"); checked: appearance.panel.approvalSource?.enabled ?? false; onToggled: appearance.panel.approvalSource.enabled = checked }
                        Toggle { offered: !appearance.panel.nativeShell; text: Language.text("Tamamlanan AI işleri için bildirim"); checked: appearance.panel.completionPopups; onToggled: appearance.panel.completionPopups = checked }
                        CompletionQuietHours {
                            id: quietHours
                            panel: appearance.panel
                            wanted: offered && appearance.fits(searchLabel)
                            highlighted: appearance.highlightedRow === quietHours
                        }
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
                    index: 9
                    Group {
                        title: Language.text("Bize destek ol!")
                        Link { objectName: "supportDonate"; offered: appearance.panel.donateUrl !== ""; text: Language.text("Bağış yap"); hint: Language.text("Prisma ücretsiz, bağışla gelişiyor"); symbol: "heart"; onClicked: Qt.openUrlExternally(appearance.panel.donateUrl) }
                        Link { objectName: "supportStar"; text: Language.text("GitHub'da yıldız ver"); hint: Language.text("Ücretsiz, başkalarının Prisma'yı bulmasını sağlar"); symbol: "spark"; onClicked: Qt.openUrlExternally(appearance.panel.projectUrl) }
                        Link { objectName: "supportReport"; text: Language.text("Hata bildir ya da fikir öner"); symbol: "text"; onClicked: Qt.openUrlExternally(appearance.panel.projectUrl + "/issues") }
                    }
                    Group {
                        title: Language.text("Hatırlatma")
                        Toggle { objectName: "supportReminders"; text: Language.text("Ara sıra hatırlat"); hint: Language.text("En çok günde bir kez, adada kısa bir mesaj"); checked: appearance.panel.supportReminders; onToggled: appearance.panel.supportReminders = checked }
                    }
                }
                Section {
                    index: 8
                    Group {
                        title: Language.text("Kısayollar")
                        Link {
                            objectName: "shortcutRefresh"
                            text: Language.text("Kısayol listesini yenile")
                            hint: Language.text("Yalnızca Prisma kayıtları; sistem geneli denetlenmez.")
                            symbol: "refresh"
                            onClicked: appearance.refreshShortcuts()
                        }
                        Repeater {
                            model: [["command-palette", Language.text("Arama")], ["clipboard-history", Language.text("Pano geçmişi")], ["snip", Language.text("Alan yakala ve düzenle")], ["record", Language.text("Ekran kaydı")],
                                ["moment", Language.text("Son anı kaydet")], ["gif", "GIF"], ["code", Language.text("Karekod oku")], ["copy-text", Language.text("Yazı kopyala")], ["pick-color", Language.text("Renk seç")],
                                ["emoji", Language.text("Emoji ve simgeler")], ["notes", Language.text("Notlar")], ["translate", Language.text("Seçili metni çevir")], ["game", Language.text("Oyun paneli")], ["dictate", Language.text("Konuşarak yazma")],
                                ["close-page", Language.text("Açık sayfayı kapat")]]
                            Line {
                                id: keyLine
                                required property var modelData
                                objectName: "shortcutRow-" + modelData[0]
                                readonly property var reading: appearance.shortcutReport[modelData[0]]
                                readonly property string reportState: reading?.state ?? "unavailable"
                                readonly property string badge: reportState === "duplicate" ? Language.text("Çakışma") :
                                    reportState === "unassigned" ? Language.text("Atanmamış") : reportState === "unavailable" ? Language.text("Bilinmiyor") : ""
                                readonly property string duplicateText: appearance.shortcutText(reading?.duplicates ?? [])
                                offered: (modelData[0] !== "dictate" || appearance.speech?.ready === true || reading !== undefined)
                                    && (modelData[0] !== "close-page" || reading !== undefined)
                                wrapCopy: true
                                implicitHeight: Math.max(hint ? 38 : 30, copyHeight + 2 * Look.unit)
                                text: modelData[1]
                                hint: appearance.shortcutText(reading?.sequences ?? [])
                                words: Language.text("Kısayollar") + " " + hint + " " + badge
                                Accessible.role: Accessible.StaticText
                                Accessible.name: text + (hint ? " · " + hint : "") + (badge ? " · " + badge : "")
                                Accessible.description: duplicateText
                                HoverHandler { id: keyHover }
                                PanelToolTip {
                                    visible: keyHover.hovered && keyLine.hint !== ""
                                    text: keyLine.hint + (keyLine.duplicateText ? " · " + Language.text("Çakışma") + ": " + keyLine.duplicateText : "")
                                }
                                Text {
                                    visible: keyLine.badge !== ""
                                    text: keyLine.badge
                                    color: keyLine.reportState === "duplicate" ? (Look.light ? "#9e4820" : "#ffc183") : Look.quiet
                                    font { family: appearance.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
                                }
                            }
                        }
                        Link { objectName: "shortcutSettings"; offered: typeof desktop.openShortcutSettings === "function"; text: Language.text("Kısayolları değiştir"); hint: Language.text("KDE ayarlarında Prizma’yı seç"); symbol: "gear"; onClicked: if (desktop.openShortcutSettings()) appearance.panel.mode = "" }
                    }
                }

            }
        }
        FileDialog {
            id: backupDialog
            title: Language.text("Prisma yedeğini seç")
            fileMode: FileDialog.OpenFile
            nameFilters: ["JSON (*.json)"]
            onAccepted: appearance.considerBackup(selectedFile)
        }

        component Section: ColumnLayout {
            id: part
            required property int index
            property bool open: true
            readonly property var searchGroups: part.children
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
            readonly property var searchRows: stack.children
            readonly property bool wanted: Array.from(stack.children).some(line => line.wanted === true)
            visible: wanted
            Layout.fillWidth: true
            spacing: Look.unit
            Text {
                Layout.leftMargin: Look.unit
                text: group.title
                color: Look.quiet
                font { family: appearance.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: stack.implicitHeight + 2 * Look.unit
                radius: Look.cardRadius
                color: Look.card
                ColumnLayout {
                    id: stack
                    anchors { fill: parent; leftMargin: Look.inset; rightMargin: Look.gap; topMargin: Look.unit; bottomMargin: Look.unit }
                    spacing: 0
                }
            }
        }
        component Toggle: CompactCheckBox {
            id: toggleRow
            property bool searchable: true
            readonly property string searchLabel: text
            property bool offered: true
            property string words: ""
            readonly property bool wanted: offered && appearance.fits(text + " " + hint + " " + words)
            visible: wanted
            Rectangle { anchors.fill: parent; radius: Look.corner(8); color: "transparent"; border.color: appearance.panel.accent; border.width: 1; visible: appearance.highlightedRow === toggleRow }
        }
        component Line: Item {
            id: line
            property bool searchable: true
            readonly property string searchLabel: text
            property string text
            property string hint: ""
            property string words: ""
            property bool wrapCopy: false
            readonly property real copyHeight: copy.implicitHeight
            property bool offered: true
            default property alias controls: holder.data
            readonly property bool wanted: offered && appearance.fits(text + " " + hint + " " + words)
            visible: wanted
            Layout.fillWidth: true
            implicitHeight: 40
            Column {
                id: copy
                anchors { left: parent.left; leftMargin: 2; right: holder.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                spacing: 1
                Text {
                    width: parent.width; text: line.text; textFormat: Text.PlainText
                    wrapMode: line.wrapCopy ? Text.Wrap : Text.NoWrap; elide: line.wrapCopy ? Text.ElideNone : Text.ElideRight
                    color: appearance.panel.ink; font { family: appearance.panel.typeface; pixelSize: Look.bodySize }
                }
                Text {
                    width: parent.width; visible: text !== ""; text: line.hint; textFormat: Text.PlainText
                    wrapMode: line.wrapCopy ? Text.Wrap : Text.NoWrap; elide: line.wrapCopy ? Text.ElideNone : Text.ElideRight
                    color: Look.quiet; font { family: appearance.panel.typeface; pixelSize: Look.type(10) }
                }
            }
            RowLayout { id: holder; anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 5 }
            Rectangle { anchors.fill: parent; radius: Look.corner(8); color: "transparent"; border.color: appearance.panel.accent; border.width: 1; visible: appearance.highlightedRow === line }
        }
        // Puts one value back; there only once it was changed.
        component Undo: PanelButton {
            required property string key
            visible: appearance.panel.customized[key] !== undefined
            Layout.preferredWidth: 24; Layout.preferredHeight: 24
            iconOnly: true; symbol: "undo"; iconSize: 12; iconInk: Look.quiet
            text: Language.text("Eski haline getir")
            onClicked: appearance.panel.customize(key, undefined)
        }
        component Slide: Line {
            id: slide
            required property string key
            property string unit: ""
            property int step: 1
            implicitHeight: hint ? 42 : 32
            Undo { key: slide.key }
            PanelSlider {
                objectName: "custom-" + slide.key
                Layout.preferredWidth: 126
                Layout.preferredHeight: 24
                accent: appearance.panel.accent
                from: Look.bounds[slide.key][0]; to: Look.bounds[slide.key][1]; stepSize: slide.step
                value: Look.get(slide.key)
                Accessible.name: slide.text
                onMoved: appearance.panel.customize(slide.key, Math.round(value))
            }
            Text { Layout.preferredWidth: 46; horizontalAlignment: Text.AlignRight; text: Look.get(slide.key) + slide.unit; color: (Look.light ? Look.ink : "#d5d5d9"); font { family: appearance.panel.typeface; pixelSize: Look.captionSize; features: ({ "tnum": 1 }) } }
        }
        component Option: Toggle {
            required property string key
            objectName: "custom-" + key
            checked: Look.get(key)
            onToggled: appearance.panel.customize(key, checked)
        }
        component Pick: Line {
            id: pick
            required property string key
            property var options: []
            property int room: 200
            SegmentRow {
                Layout.preferredWidth: pick.room
                implicitHeight: 32
                color: Look.raised
                options: pick.options
                chosen: Look.get(pick.key)
                onPicked: value => appearance.panel.customize(pick.key, value)
            }
        }
        component Colour: Line {
            id: colour
            required property string key
            property var choices: []
            Undo { key: colour.key }
            Repeater {
                model: colour.choices
                Button {
                    id: dab
                    required property string modelData
                    required property int index
                    objectName: "colour-" + colour.key + "-" + index
                    Layout.preferredWidth: 20; Layout.preferredHeight: 20
                    padding: 0
                    Accessible.name: colour.text + " " + modelData
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    onClicked: appearance.panel.customize(colour.key, modelData)
                    background: Rectangle { radius: 10; color: dab.modelData; border { width: Look.get(colour.key) === dab.modelData ? 2 : 1; color: Look.get(colour.key) === dab.modelData ? (Look.light ? Look.ink : "#f5f5f7") : "#4a4a4e" } }
                }
            }
            PanelTextField {
                objectName: "colourText-" + colour.key
                Layout.preferredWidth: 72
                Layout.preferredHeight: 26
                leftPadding: 7; rightPadding: Look.unit
                maximumLength: 7
                text: Look.get(colour.key)
                placeholderText: "#rrggbb"
                Accessible.name: colour.text
                font.pixelSize: Look.captionSize
                onTextEdited: { const typed = text.trim(); const full = typed.startsWith("#") ? typed : "#" + typed; if (Look.hex(full)) appearance.panel.customize(colour.key, full.toLowerCase()) }
            }
        }
        // Leads to a page of its own.
        component Link: Button {
            id: link
            property bool searchable: true
            readonly property string searchLabel: text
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
            background: Rectangle { radius: Look.corner(11); color: link.down ? Look.chip : link.hovered ? Look.raised : "transparent"; border { width: link.visualFocus ? 1.5 : 0; color: "#f0efea" } }
            contentItem: Item {
                SymbolIcon { id: mark; anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter } width: 16; height: 16; name: link.symbol; ink: Tones.of(link.symbol) }
                Column {
                    anchors { left: mark.right; leftMargin: 10; right: chevron.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    spacing: 1
                    Text { width: parent.width; text: link.text; elide: Text.ElideRight; color: appearance.panel.ink; font { family: appearance.panel.typeface; pixelSize: Look.bodySize } }
                    Text { width: parent.width; visible: text !== ""; text: link.hint; elide: Text.ElideRight; color: Look.quiet; font { family: appearance.panel.typeface; pixelSize: Look.type(10) } }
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
            spacing: Look.gap

            Text {
                Layout.preferredWidth: 116
                elide: Text.ElideRight
                text: setting.label
                color: setting.panel.ink
                font { family: setting.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium }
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
                font { family: setting.panel.typeface; pixelSize: Look.captionSize }
            }
        }
    }
}
