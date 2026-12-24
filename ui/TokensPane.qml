import QtQuick
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: pane
    required property var panel
    readonly property var api: panel.tokens
    property bool showProjects: false
    readonly property bool projectView: showProjects && !panel.apiTokens
    readonly property string projectQuery: projectSearch.text.trim().toLocaleLowerCase()
    onProjectViewChanged: if (!projectView) projectSearch.clear()
    spacing: 8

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
            anchors.margins: 8
            spacing: 8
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
                    font { family: pane.panel.typeface; pixelSize: 12; weight: Font.DemiBold }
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
                    font { family: pane.panel.typeface; pixelSize: 10 }
                }
            }
            PanelButton {
                objectName: "openActivePromptSource"
                visible: !!pane.panel.promptNotifications && !!activity.status?.session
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
                font { family: pane.panel.typeface; pixelSize: 12; weight: Font.DemiBold }
            }
        }
    }

    PanelCard {
        objectName: "usageLimits"
        Layout.fillWidth: true
        Layout.preferredHeight: limitRows.implicitHeight + 18
        visible: pane.panel.limits.length > 0
        ColumnLayout {
            id: limitRows
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 9 }
            spacing: 7
            Text {
                text: Language.text("Plan limitleri")
                color: pane.panel.ink
                font { family: pane.panel.typeface; pixelSize: 12; weight: Font.DemiBold }
            }
            Repeater {
                model: {
                    const rows = []
                    for (const row of pane.panel.limits) {
                        if (row.unavailable) rows.push({ source: row.source, unavailable: true })
                        for (const window of row.windows)
                            rows.push(Object.assign({ source: row.source, unavailable: false }, window))
                    }
                    return rows
                }
                delegate: ColumnLayout {
                    id: limit
                    objectName: "usageLimitRow"
                    required property var modelData
                    readonly property color tone: modelData.used >= 95 ? "#ffad9d" : modelData.used >= 80 ? "#f2c583"
                        : pane.panel.providerBrand(modelData.source).color
                    Layout.fillWidth: true
                    spacing: 4
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: limit.modelData.source + (limit.modelData.unavailable ? "" : " · " + pane.panel.limitName(limit.modelData))
                            color: pane.panel.ink
                            font { family: pane.panel.typeface; pixelSize: 11 }
                        }
                        Text {
                            text: limit.modelData.unavailable ? Language.text("T3 Code şu an okuyamıyor")
                                : limit.modelData.used + "% · " + pane.panel.resetText(limit.modelData.resetsAt)
                            color: pane.panel.muted
                            font { family: pane.panel.typeface; pixelSize: 10 }
                        }
                    }
                    GlowBar {
                        Layout.fillWidth: true
                        visible: !limit.modelData.unavailable
                        tone: limit.tone
                        progress: (limit.modelData.used ?? 0) / 100
                    }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 5
        PanelButton {
            objectName: "localTokenScope"
            text: Language.text("Yerel oturumlar")
            iconOnly: false
            Layout.fillWidth: true
            Layout.minimumWidth: 95
            Layout.preferredHeight: 32
            selected: !pane.panel.apiTokens
            accent: pane.panel.accent
            onClicked: pane.panel.tokenScope = "local"
        }
        PanelButton {
            objectName: "accountTokenScope"
            text: Language.text("API hesapları")
            Layout.fillWidth: true
            Layout.minimumWidth: 95
            Layout.preferredHeight: 32
            selected: pane.panel.apiTokens
            accent: pane.panel.accent
            onClicked: pane.panel.tokenScope = "api"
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

    PanelButton {
        objectName: "projectTokenScope"
        visible: !pane.panel.apiTokens
        text: pane.projectView ? Language.text("Sağlayıcıya göre göster") : Language.text("Projeye göre göster")
        iconOnly: false
        accent: pane.panel.accent
        selected: pane.projectView
        Layout.fillWidth: true
        Layout.preferredHeight: 28
        onClicked: pane.showProjects = !pane.showProjects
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
                anchors.margins: 8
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
                        font { family: pane.panel.typeface; pixelSize: 12; weight: Font.DemiBold }
                    }
                    Text {
                        text: provider.countReady ? pane.panel.shortTokens(provider.modelData.input + provider.modelData.output) : "—"
                        color: pane.panel.ink
                        font { family: pane.panel.typeface; pixelSize: 13; weight: Font.DemiBold }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    visible: provider.countReady
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    text: (pane.projectView ? Language.text("Proje toplamı") + " · " : provider.modelData.source + " · ") + Language.text("Giriş ") + Language.locale().toString(provider.modelData.input, "f", 0)
                        + Language.text(" · Çıkış ") + Language.locale().toString(provider.modelData.output, "f", 0)
                    color: pane.panel.muted
                    font { family: pane.panel.typeface; pixelSize: 10 }
                }
                PanelButton {
                    visible: pane.projectView && !provider.searchingSessions && provider.modelData.attributed && (provider.modelData.sessions?.length ?? 0) > 0
                    text: provider.expanded ? Language.text("Oturumları gizle") : Language.text("Oturumları göster")
                    iconOnly: false
                    accent: pane.panel.accent
                    Layout.preferredHeight: 24
                    onClicked: provider.expanded = !provider.expanded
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
                        font { family: pane.panel.typeface; pixelSize: 10 }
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
                    font { family: pane.panel.typeface; pixelSize: 10 }
                }
                Text {
                    Layout.fillWidth: true
                    visible: !provider.countReady && provider.modelData.pending
                    text: Language.text("Rapor alınıyor…")
                    color: pane.panel.muted
                    font { family: pane.panel.typeface; pixelSize: 10 }
                }
            }
        }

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
                font { family: pane.panel.typeface; pixelSize: 11 }
            }
            TextEdit {
                visible: pane.panel.apiTokens
                Layout.fillWidth: true
                text: "PRIZMA_OPENAI_ADMIN_KEY\nPRIZMA_ANTHROPIC_ADMIN_KEY"
                textFormat: TextEdit.PlainText
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.Wrap
                color: pane.panel.ink
                font { family: "monospace"; pixelSize: 10 }
            }
            Item { Layout.fillHeight: true }
        }
    }
}
