import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

ColumnLayout {
    id: pane
    required property var panel
    readonly property var api: panel.tokens
    readonly property var limitApi: panel.limitSource
    readonly property bool feedSupported: limitApi?.customFeedSupported === true
    readonly property bool httpsSupported: feedSupported && typeof limitApi?.chooseCustomHttps === "function"
    readonly property bool httpsActive: limitApi?.customFeedKind === "https"
    property bool feedSelectionFailed: false
    property bool httpsEditing: false
    Connections {
        target: pane.panel
        function onPresentationModeChanged() {
            if (pane.panel.presentationMode) {
                pane.httpsEditing = false
                httpsInput.clear()
            }
        }
    }

    function feedStatus(status) {
        if (httpsActive) {
            switch (status) {
            case "ready": return Language.text("HTTPS limit kaynağı güncel")
            case "loading": return Language.text("HTTPS limit kaynağı okunuyor")
            case "refreshing": return Language.text("HTTPS limit kaynağı yenileniyor")
            case "stale": return Language.text("HTTPS limit verisi eskimiş; gösterilmiyor")
            case "invalid": return Language.text("HTTPS limit verisi geçersiz veya sınırı aşıyor")
            default: return Language.text("HTTPS limit kaynağına erişilemiyor")
            }
        }
        switch (status) {
        case "ready": return Language.text("Yerel limit kaynağı güncel")
        case "stale": return Language.text("Yerel limit verisi eskimiş; gösterilmiyor")
        case "invalid": return Language.text("Limit dosyası geçersiz veya sınırı aşıyor")
        case "unavailable": return Language.text("Limit dosyası okunamıyor")
        default: return Language.text("Yerel JSON limit kaynağı kapalı")
        }
    }

    FileDialog {
        id: chooseLimits
        title: Language.text("Yerel JSON limit dosyasını seç")
        fileMode: FileDialog.OpenFile
        nameFilters: ["JSON (*.json)"]
        onAccepted: {
            pane.feedSelectionFailed = !pane.limitApi.chooseCustomFeed(selectedFile)
            if (!pane.feedSelectionFailed) {
                pane.httpsEditing = false
                httpsInput.clear()
            }
        }
    }
    property bool showProjects: false
    readonly property bool projectView: showProjects && !panel.apiTokens
    readonly property string projectQuery: projectSearch.text.trim().toLocaleLowerCase()
    onProjectViewChanged: if (!projectView) projectSearch.clear()
    spacing: Look.gap

    function projectMatches(project) {
        const name = project.attributed ? project.name : Language.text("Projeye bağlanamadı")
        return String(name ?? "").toLocaleLowerCase().includes(projectQuery)
    }

    function sessionMatches(session) {
        const label = session.source ? session.source + " #" + session.name : Language.text("Diğer / oturum ayrıntısı yok")
        return label.toLocaleLowerCase().includes(projectQuery)
    }

    Component.onCompleted: if (api) api.refresh(false)

    SectionHeading { panel: pane.panel; title: Language.text("Model kullanımı"); Layout.fillWidth: true }

    PanelCard {
        id: activity
        accent: brand.color
        light: status?.active ? 0.7 : 0
        readonly property var status: pane.panel.promptActivity
        readonly property var brand: pane.panel.providerBrand(status?.source)
        Layout.fillWidth: true
        Layout.preferredHeight: 50
        visible: !!status

        RowLayout {
            anchors.fill: parent
            anchors.margins: Look.gap
            spacing: Look.gap
            SymbolIcon {
                Layout.preferredWidth: 17
                Layout.preferredHeight: 17
                name: activity.brand.icon
                ink: activity.brand.color
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    objectName: "promptSourceLabel"
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: [activity.status?.source, activity.status?.project, activity.status?.model].filter(Boolean).join(" · ")
                    color: pane.panel.ink
                    font { family: pane.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
                }
                Text {
                    objectName: "promptStatusLabel"
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: !activity.status ? "" : pane.panel.promptStatus(activity.status)
                        + (activity.status.planTotal > 0 ? " · " + activity.status.planDone + "/"
                            + activity.status.planTotal + Language.text(" plan adımı")
                            : activity.status.tools > 0 ? " · " + activity.status.tools + Language.text(" tamamlanan araç adımı") : "")
                    color: pane.panel.muted
                    font { family: pane.panel.typeface; pixelSize: Look.type(10) }
                }
            }
            PanelButton {
                objectName: "openActivePromptSource"
                visible: !!pane.panel.promptNotifications && !!activity.status?.session && !activity.status?.agentFeed
                text: Language.text("Oturumu aç")
                iconOnly: false
                accent: pane.panel.accent
                Layout.preferredHeight: 27
                onClicked: {
                    // Fold the page away, or it stays on top of the window that was just raised.
                    if (pane.panel.promptNotifications.openSession(activity.status.source,
                          activity.status.session, activity.status.cwd ?? ""))
                        pane.panel.mode = ""
                    else
                        pane.panel.report(Language.text("Oturum açılamadı."))
                }
            }
            Text {
                text: activity.status ? pane.panel.promptElapsed(activity.status) : ""
                color: pane.panel.ink
                font { family: pane.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
            }
        }
    }

    PanelCard {
        objectName: "usageLimits"
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(220, limitRows.implicitHeight + 2 * Look.inset)
        visible: pane.panel.limits.length > 0 || pane.feedSupported
        Flickable {
            anchors.fill: parent
            anchors.margins: Look.inset
            contentWidth: width
            contentHeight: limitRows.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            ColumnLayout {
                id: limitRows
                width: parent.width
                spacing: Look.gap
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: Language.text("Plan limitleri")
                        color: pane.panel.ink
                        font { family: pane.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
                    }
                    PanelButton {
                        objectName: "localLimitChoose"
                        visible: pane.feedSupported
                        text: Language.text("Yerel JSON limit dosyasını seç")
                        symbol: "folder"
                        iconOnly: true
                        Layout.preferredWidth: Look.controlHeight
                        Layout.preferredHeight: Look.controlHeight
                        enabled: !pane.panel.presentationMode
                        onClicked: chooseLimits.open()
                    }
                    PanelButton {
                        objectName: "httpsLimitChoose"
                        visible: pane.httpsSupported
                        text: Language.text("HTTPS limit kaynağı"); symbol: "globe"; iconOnly: true
                        selected: pane.httpsEditing
                        Layout.preferredWidth: Look.controlHeight
                        Layout.preferredHeight: Look.controlHeight
                        enabled: !pane.panel.presentationMode
                        onClicked: {
                            pane.feedSelectionFailed = false
                            pane.httpsEditing = !pane.httpsEditing
                            if (pane.httpsEditing) httpsInput.forceActiveFocus()
                            else httpsInput.clear()
                        }
                    }
                    PanelButton {
                        objectName: "localLimitRefresh"
                        visible: pane.feedSupported && pane.limitApi?.customFeedEnabled === true
                        text: Language.text("Yenile"); symbol: "refresh"; iconOnly: true
                        Layout.preferredWidth: Look.controlHeight; Layout.preferredHeight: Look.controlHeight
                        onClicked: pane.limitApi.refresh()
                    }
                    PanelButton {
                        objectName: "localLimitRemove"
                        visible: pane.feedSupported && pane.limitApi?.customFeedEnabled === true
                        text: pane.httpsActive ? Language.text("HTTPS limit kaynağını kaldır") : Language.text("Yerel limit kaynağını kaldır")
                        symbol: "close"; iconOnly: true
                        Layout.preferredWidth: Look.controlHeight; Layout.preferredHeight: Look.controlHeight
                        onClicked: {
                            pane.feedSelectionFailed = false
                            pane.httpsEditing = false
                            httpsInput.clear()
                            pane.limitApi.removeCustomFeed()
                        }
                    }
                }
                ColumnLayout {
                    visible: pane.httpsEditing && !pane.panel.presentationMode
                    Layout.fillWidth: true
                    spacing: Look.unit
                    RowLayout {
                        Layout.fillWidth: true
                        PanelTextField {
                            id: httpsInput
                            objectName: "httpsLimitAddress"
                            Layout.fillWidth: true
                            Layout.minimumWidth: 32
                            Layout.preferredHeight: Look.controlHeight
                            maximumLength: 2048
                            placeholderText: "https://…/limits.json"
                            Accessible.name: Language.text("HTTPS limit adresi")
                        }
                        PanelButton {
                            objectName: "httpsLimitEnable"
                            Layout.preferredHeight: Look.controlHeight
                            text: Language.text("Etkinleştir")
                            enabled: pane.httpsSupported && !pane.panel.presentationMode
                                && pane.limitApi.validCustomHttps(httpsInput.text.trim())
                            accent: pane.panel.accent
                            onClicked: {
                                if (pane.limitApi.chooseCustomHttps(httpsInput.text.trim())) {
                                    pane.httpsEditing = false
                                    pane.feedSelectionFailed = false
                                    httpsInput.clear()
                                }
                            }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: Language.text("Kimlik bilgisi içermeyen HTTPS adresi. Yerel kaynağın yerini alır ve yalnız etkinleştirince bağlantı kurar.")
                        color: pane.panel.muted
                        font { family: pane.panel.typeface; pixelSize: Look.captionSize }
                    }
                }
                Text {
                    objectName: "localLimitStatus"
                    visible: pane.feedSupported
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: pane.feedSelectionFailed ? Language.text("Yerel bir JSON dosyası seçilemedi") : pane.feedStatus(pane.limitApi?.customFeedStatus)
                    color: pane.panel.muted
                    font { family: pane.panel.typeface; pixelSize: Look.captionSize }
                }
                Repeater {
                    // One reading for each window of each distinct account. This avoids
                    // hiding a daily or weekly quota behind the tightest one.
                    model: {
                        const readings = []
                        for (const row of pane.panel.limits) {
                            for (const window of row.windows ?? []) {
                                readings.push({ source: row.source, tight: window,
                                    all: pane.panel.limitName(window) + " · " + Language.text("%1% kaldı").arg(100 - window.used)
                                        + ", " + pane.panel.resetText(window.resetsAt) })
                            }
                        }
                        return readings
                    }
                    delegate: ColumnLayout {
                        id: limit
                        objectName: "usageLimitRow"
                        required property var modelData
                        readonly property int remaining: 100 - modelData.tight.used
                        readonly property color tone: remaining <= 5 ? "#ffad9d" : remaining <= 20 ? "#f2c583"
                            : pane.panel.providerBrand(modelData.source).color
                        Layout.fillWidth: true
                        spacing: Look.unit
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Look.gap
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                text: limit.modelData.source + " · " + pane.panel.limitName(limit.modelData.tight)
                                color: pane.panel.ink
                                font { family: pane.panel.typeface; pixelSize: Look.captionSize }
                            }
                            Text {
                                text: pane.panel.resetText(limit.modelData.tight.resetsAt)
                                color: pane.panel.muted
                                font { family: pane.panel.typeface; pixelSize: Look.type(10) }
                            }
                            Text {
                                text: Language.text("%1% kaldı").arg(limit.remaining)
                                color: limit.remaining <= 20 ? limit.tone : pane.panel.ink
                                font { family: pane.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
                            }
                        }
                        GlowBar { Layout.fillWidth: true; tone: limit.tone; progress: limit.remaining / 100 }
                        Text {
                            objectName: "limitRunwayEstimate"
                            Layout.fillWidth: true
                            visible: (limit.modelData.tight.estimatedExhaustionAt ?? 0) > pane.panel.clock.getTime()
                            text: visible ? Language.text("Bu tempoda tahmini limit: %1").arg(pane.panel.resetText(limit.modelData.tight.estimatedExhaustionAt)) : ""
                            textFormat: Text.PlainText
                            color: pane.panel.muted
                            font { family: pane.panel.typeface; pixelSize: Look.type(10) }
                        }
                        HoverHandler { id: limitHover }
                        PanelToolTip { parent: limit; text: limit.modelData.all; visible: limitHover.hovered }
                    }
                }
                Text {
                    readonly property var silent: Array.from(pane.panel.limits).filter(row => row.unavailable).map(row => row.source)
                    visible: silent.length > 0
                    text: silent.join(", ") + ": " + Language.text("T3 Code şu an okuyamıyor")
                    color: pane.panel.muted
                    font { family: pane.panel.typeface; pixelSize: Look.type(10) }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 5
        PanelButton {
            objectName: "localTokenScope"
            text: Language.text("Yerel")
            iconOnly: false
            Layout.fillWidth: true
            Layout.minimumWidth: 60
            Layout.preferredWidth: 80
            Layout.preferredHeight: 32
            selected: !pane.panel.apiTokens
            accent: pane.panel.accent
            onClicked: pane.panel.tokenScope = "local"
        }
        PanelButton {
            objectName: "accountTokenScope"
            text: "API"
            Layout.fillWidth: true
            Layout.minimumWidth: 60
            Layout.preferredWidth: 80
            Layout.preferredHeight: 32
            selected: pane.panel.apiTokens
            accent: pane.panel.accent
            onClicked: pane.panel.tokenScope = "api"
        }
        PanelButton {
            objectName: "projectTokenScope"
            visible: !pane.panel.apiTokens
            text: Language.text("Projeye göre")
            symbol: "folder"
            iconSize: 13
            accent: pane.panel.accent
            selected: pane.projectView
            Layout.fillWidth: true
            Layout.minimumWidth: 60
            Layout.preferredWidth: 110
            Layout.preferredHeight: 32
            onClicked: pane.showProjects = !pane.showProjects
        }
        PanelButton {
            text: Language.text("Yenile")
            symbol: "refresh"
            iconOnly: true
            Layout.preferredWidth: 30
            Layout.preferredHeight: 32
            enabled: pane.api && !pane.api.refreshing
            accent: pane.panel.accent
            onClicked: pane.api.refresh(true)
        }
    }

    PanelTextField {
        id: projectSearch
        objectName: "projectTokenSearch"
        visible: pane.projectView
        enabled: visible
        Layout.fillWidth: true
        Layout.preferredHeight: 30
        maximumLength: 120
        placeholderText: Language.text("Proje veya oturum ara")
        Accessible.name: placeholderText
    }

    ListView {
        id: rows
        objectName: "tokenUsageRows"
        Layout.fillWidth: true
        Layout.fillHeight: true
        model: {
            if (!pane.projectView) return pane.panel.tokenRows
            const projects = pane.api?.projects ?? []
            return !pane.projectQuery ? projects : Array.from(projects).filter(project =>
                pane.projectMatches(project) || Array.from(project.sessions ?? []).some(pane.sessionMatches))
        }
        clip: true
        spacing: 5
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        delegate: PanelCard {
            id: provider
            required property var modelData
            readonly property var brand: pane.panel.providerBrand(modelData.source, modelData.name)
            readonly property var sessions: modelData.sessions ?? []
            readonly property bool searchingSessions: pane.projectView && !!pane.projectQuery && !pane.projectMatches(modelData)
            property bool expanded: false
            onModelDataChanged: expanded = false
            readonly property bool countReady: !pane.panel.apiTokens || modelData.ready
            width: ListView.view.width - 5
            height: details.implicitHeight + 16

            ColumnLayout {
                id: details
                anchors.fill: parent
                anchors.margins: Look.gap
                spacing: 5

                RowLayout {
                    Layout.fillWidth: true
                    SymbolIcon {
                        Layout.preferredWidth: 14
                        Layout.preferredHeight: 14
                        visible: !pane.projectView
                        name: provider.brand.icon
                        ink: provider.brand.color
                    }
                    Text {
                        Layout.fillWidth: true
                        text: pane.projectView && !provider.modelData.attributed
                            ? Language.text("Projeye bağlanamadı") : provider.modelData.name
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: pane.panel.ink
                        font { family: pane.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
                    }
                    Text {
                        text: provider.countReady ? pane.panel.shortTokens(provider.modelData.input + provider.modelData.output) : "—"
                        color: pane.panel.ink
                        font { family: pane.panel.typeface; pixelSize: Look.type(13); weight: Font.DemiBold }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Look.gap
                    Text {
                        Layout.fillWidth: true
                        visible: provider.countReady
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        text: (pane.projectView ? Language.text("Proje toplamı") + " · " : provider.modelData.source + " · ") + Language.text("Giriş ") + Language.locale().toString(provider.modelData.input, "f", 0)
                            + Language.text(" · Çıkış ") + Language.locale().toString(provider.modelData.output, "f", 0)
                        color: pane.panel.muted
                        font { family: pane.panel.typeface; pixelSize: Look.type(10) }
                    }
                    PanelButton {
                        visible: pane.projectView && !provider.searchingSessions && provider.modelData.attributed && (provider.modelData.sessions?.length ?? 0) > 0
                        text: provider.expanded ? Language.text("Gizle") : Language.text("Oturumlar")
                        iconOnly: false
                        accent: pane.panel.accent
                        Layout.preferredHeight: 22
                        onClicked: provider.expanded = !provider.expanded
                    }
                }
                Repeater {
                    model: !pane.projectView ? [] : provider.searchingSessions
                        ? Array.from(provider.sessions).filter(pane.sessionMatches)
                        : provider.expanded ? provider.sessions : []
                    delegate: Text {
                        required property var modelData
                        objectName: "tokenSessionDetail"
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: pane.panel.muted
                        font { family: pane.panel.typeface; pixelSize: Look.type(10) }
                        text: (modelData.source ? modelData.source + " #" + modelData.name
                              : Language.text("Diğer / oturum ayrıntısı yok")) + " · "
                              + pane.panel.shortTokens(modelData.input + modelData.output)
                    }
                }
                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    text: provider.modelData.error ?? ""
                    color: "#f4beb0"
                    font { family: pane.panel.typeface; pixelSize: Look.type(10) }
                }
                Text {
                    Layout.fillWidth: true
                    visible: !provider.countReady && provider.modelData.pending
                    text: Language.text("Rapor alınıyor…")
                    color: pane.panel.muted
                    font { family: pane.panel.typeface; pixelSize: Look.type(10) }
                }
            }
        }

        ListFade { parent: rows; list: rows; z: 2; anchors.rightMargin: 5 }
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 6
            visible: rows.count === 0
            spacing: 7

            Text {
                Layout.fillWidth: true
                text: pane.panel.apiTokens ? Language.text("Kuruluş raporu için yönetici anahtarını Prizma’nın ortamına ekle.")
                    : pane.projectView && pane.projectQuery ? Language.text("Eşleşen sonuç yok.")
                    : pane.api && pane.api.refreshing ? Language.text("Yerel kullanım okunuyor…")
                    : Language.text("Bugün için Codex veya Claude Code token kaydı bulunamadı.")
                wrapMode: Text.WordWrap
                color: pane.panel.muted
                font { family: pane.panel.typeface; pixelSize: Look.captionSize }
            }
            TextEdit {
                persistentSelection: true
                EditorMenu {}
                visible: pane.panel.apiTokens
                Layout.fillWidth: true
                text: "PRIZMA_OPENAI_ADMIN_KEY\nPRIZMA_ANTHROPIC_ADMIN_KEY"
                textFormat: TextEdit.PlainText
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.Wrap
                color: pane.panel.ink
                font { family: "monospace"; pixelSize: Look.type(10) }
            }
            Item { Layout.fillHeight: true }
        }
    }
}
