pragma ComponentBehavior: Bound
import QtQuick
import "Language.js" as Language
import "Tones.js" as Tones
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: pane
    objectName: "sessionsPane"
    required property var panel
    readonly property var notifications: panel.promptNotifications
    readonly property var desktopFeed: typeof prizmaDesktopFeed === "undefined" ? null : prizmaDesktopFeed
    readonly property var history: [...(notifications?.history ?? []), ...(desktopFeed?.history ?? [])]
        .filter(row => row.at > panel.clearedHistoryAt)
        .sort((a, b) => b.at - a.at)
    readonly property var sessions: panel.previewPrompt ? [panel.previewPrompt] : panel.promptActivities
    readonly property bool showingHistory: panel.sessionHistory
    property string routeError: ""
    spacing: 8

    function selectHistory(show) {
        panel.sessionHistory = show
        routeError = ""
        rows.positionViewAtBeginning()
    }

    function openRow(row) {
        const opened = row.desktop ? desktopFeed.open(row.id) : notifications && (showingHistory
            ? notifications.openHistory(row.id)
            : notifications.openSession(row.source, row.session ?? "", row.cwd ?? ""))
        if (opened)
            panel.mode = ""
        else
            routeError = row.desktop ? Language.text("Bildirim açılamadı.") : Language.text("Oturum açılamadı.")
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 5

        PanelButton {
            objectName: "sessionsTab"
            text: Language.text("Oturumlar")
            symbol: "terminal"
            accent: pane.panel.accent
            selected: !pane.showingHistory
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            onClicked: pane.selectHistory(false)
        }
        PanelButton {
            objectName: "notificationHistoryTab"
            text: Language.text("Bildirim geçmişi")
            symbol: "history"
            accent: pane.panel.accent
            selected: pane.showingHistory
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            onClicked: pane.selectHistory(true)
        }
        PanelButton {
            objectName: "sessionsUsageButton"
            text: Language.text("Model kullanımı")
            symbol: "tokens"
            iconOnly: true
            accent: pane.panel.accent
            Layout.preferredWidth: 30
            Layout.preferredHeight: 30
            onClicked: pane.panel.toggle("tokens", true)
        }
    }

    ListView {
        id: rows
        objectName: pane.showingHistory ? "notificationHistoryList" : "promptSessionsList"
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: 5
        model: pane.showingHistory ? pane.history : pane.sessions
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        delegate: Button {
            id: row
            required property var modelData
            readonly property bool desktop: modelData.desktop === true
            readonly property bool actionable: !desktop || modelData.actionable === true
            readonly property var brand: { const found = desktop ? { icon: "bell", color: "#8e8e93" } : pane.panel.providerBrand(modelData.source)
                return { icon: found.icon, color: Qt.color(found.color) } }
            readonly property string project: modelData.project || modelData.model || Language.text("Oturum")
            readonly property string identity: (modelData.session ?? "").slice(-8)
            readonly property bool approval: pane.showingHistory ? modelData.approval === true : modelData.phase === "approval"
            readonly property string status: desktop ? (modelData.body || "") : pane.showingHistory
                ? (approval ? Language.text("Onay istendi") : Language.text("Yanıt tamamlandı"))
                : pane.panel.promptStatus(modelData)
            readonly property string progress: !pane.showingHistory && modelData.planTotal > 0
                ? modelData.planDone + "/" + modelData.planTotal + Language.text(" plan adımı") : ""
            readonly property date eventTime: new Date(modelData.at ?? 0)
            objectName: pane.showingHistory ? "notificationHistoryRow" : "promptSessionRow"
            width: Math.max(0, ListView.view.width - 7)
            height: 58
            padding: 10
            hoverEnabled: true
            focusPolicy: actionable ? Qt.StrongFocus : Qt.NoFocus
            Accessible.name: [modelData.source, desktop ? modelData.summary : project, status, identity].filter(Boolean).join(" · ")
            onClicked: if (actionable) pane.openRow(modelData)
            HoverHandler { cursorShape: row.actionable ? Qt.PointingHandCursor : Qt.ArrowCursor }
            ToolTip {
                id: detailsTip
                visible: row.hovered && text.length > 0
                delay: 550
                text: row.desktop ? [row.modelData.summary, row.status].filter(Boolean).join("\n") : (row.modelData.cwd ?? "")
                contentItem: Text { text: detailsTip.text; textFormat: Text.PlainText; color: pane.panel.ink; wrapMode: Text.Wrap }
                width: Math.min(implicitWidth, 320)
            }

            background: PanelCard {
                radius: 17
                accent: row.desktop ? pane.panel.glowTone : row.brand.color
                lit: row.approval
                hovered: row.actionable && row.hovered
                pressed: row.actionable && row.down
                focused: row.activeFocus
            }
            contentItem: RowLayout {
                spacing: 8
                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    radius: 12
                    readonly property color hue: row.desktop ? Tones.media("", "", row.modelData.source) : row.brand.color
                    color: appIcon.status === Image.Ready ? "#2b2b2e" : Qt.rgba(hue.r * 0.3 + 0.05, hue.g * 0.3 + 0.05, hue.b * 0.3 + 0.05, 1)
                    SymbolIcon {
                        anchors.centerIn: parent
                        width: 19
                        height: 19
                        visible: appIcon.status !== Image.Ready
                        name: row.brand.icon
                        ink: Qt.lighter(parent.hue, 1.25)
                    }
                    Image {
                        id: appIcon
                        anchors.centerIn: parent; width: 26; height: 26; sourceSize: Qt.size(78, 78)
                        readonly property string found: row.desktop ? desktop.appIcon?.(row.modelData.source) || row.modelData.icon : ""
                        source: found ? "image://desktop-icons/app/" + found : ""
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Text {
                        Layout.fillWidth: true
                        text: [row.desktop && appIcon.status === Image.Ready ? "" : row.modelData.source, row.desktop ? row.modelData.summary : row.project].filter(Boolean).join(" · ")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: pane.panel.ink
                        font { family: pane.panel.typeface; pixelSize: 13; weight: Font.DemiBold }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: [row.status, row.progress, row.identity].filter(Boolean).join(" · ")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: row.approval ? "#f2c583" : pane.panel.muted
                        font { family: pane.panel.typeface; pixelSize: 10 }
                    }
                }
                Text {
                    text: pane.showingHistory ? pane.panel.agoText(row.modelData.at ?? 0)
                        : pane.panel.promptElapsed(row.modelData)
                    color: pane.panel.muted
                    font { family: pane.panel.typeface; pixelSize: 10 }
                }
            }
        }

        EmptyState {
            anchors.centerIn: parent
            visible: rows.count === 0
            symbol: pane.showingHistory ? "history" : "terminal"
            title: pane.showingHistory ? Language.text("Henüz bildirim yok.") : Language.text("Etkin veya yeni biten oturum yok.")
            hint: pane.showingHistory ? "" : Language.text("Claude, Codex veya Gemini çalışmaya başlayınca burada görünür.")
        }
    }

    RowLayout {
        visible: pane.showingHistory && rows.count > 0
        Layout.alignment: Qt.AlignHCenter
        spacing: 12
        Text { text: rows.count + Language.text(" bildirim"); color: "#8e8e93"; font { family: pane.panel.typeface; pixelSize: 11; weight: Font.Medium } }
        PanelButton { Layout.preferredHeight: 26; quiet: true; fontSize: 11; text: Language.text("Geçmişi temizle"); onClicked: pane.panel.clearedHistoryAt = Date.now() }
    }
    Text {
        visible: text !== ""
        Layout.fillWidth: true
        text: pane.routeError
        textFormat: Text.PlainText
        color: "#f4beb0"
        font { family: pane.panel.typeface; pixelSize: 11 }
    }
}
