pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

// One project on one page: start working on it, see its time, sessions, tasks, notes and files.
ColumnLayout {
    id: page
    required property var panel
    readonly property var source: typeof prizmaProject === "undefined" ? null : prizmaProject
    readonly property var log: typeof prizmaDay === "undefined" ? null : prizmaDay
    readonly property var library: typeof prizmaWorkspaceLibrary === "undefined" ? null : prizmaWorkspaceLibrary
    readonly property var planner: panel.planner
    readonly property var profiles: Array.from(panel.layouts?.profiles ?? [])
    readonly property var week: Array.from(log?.weekEntries ?? [])
    readonly property var projects: {
        const context = panel.layouts?.projectContext?.path ?? ""
        const paths = [context].concat(...profiles.map(profile => Array.from(profile.projects ?? [])), week.map(entry => entry.project))
        return Array.from(new Set(paths.filter(Boolean))).slice(0, 10)
    }
    readonly property string path: projects.includes(panel.chosenProject) ? panel.chosenProject : projects[0] ?? ""
    readonly property string name: path.split("/").pop()
    readonly property var profile: profiles.find(entry => Array.from(entry.projects ?? []).includes(path)) ?? null
    readonly property var info: source?.info?.path === path ? source.info : ({})
    function inside(folder) { return !!path && (folder === path || String(folder ?? "").startsWith(path + "/")) }
    function spent(rows) { return Array.from(rows ?? []).filter(entry => entry.project === path).reduce((sum, entry) => sum + entry.seconds, 0) }
    readonly property var sessions: Array.from(panel.promptActivities ?? []).filter(entry => !entry.agentFeed && inside(entry.cwd))
    readonly property var tasks: Array.from(planner?.tasks ?? []).filter(task => task.projectPath === path)
    readonly property var files: Array.from(library?.recentFiles ?? []).filter(file => inside(file.path)).slice(0, 4)
    property int shelfRevision: 0
    readonly property var shelf: (shelfRevision, path && panel.tools?.projectShelf ? Array.from(panel.tools.projectShelf(path)) : [])
    readonly property var rows: [
        ...sessions.map(entry => ({ kind: "session", icon: panel.providerBrand(entry.source).icon, text: entry.source, entry,
            detail: entry.phase === "approval" ? Language.text("İzin bekliyor") : entry.active ? Language.text("Çalışıyor") : Language.text("Hazır") })),
        ...tasks.map(entry => ({ kind: "task", icon: "check", text: entry.title, entry, detail: "" })),
        ...shelf.map(entry => ({ kind: "shelf", icon: ({ note: "note", link: "link", command: "terminal" })[entry.kind] ?? "folder", text: entry.name, entry,
            detail: entry.kind === "note" || entry.kind === "command" ? Language.text("Tıkla, kopyala") : "" })),
        ...files.map(entry => ({ kind: "file", icon: "history", text: entry.name, entry, detail: Language.text("Son dosya") }))
    ]
    spacing: 9

    onPathChanged: if (path) source?.look(path)
    Component.onCompleted: {
        if (path) source?.look(path)
        log?.refresh()
        library?.refreshRecentFiles?.()
    }

    function start() {
        // The saved layout opens everything; without one the project's own editor is the best start.
        if (profile) { panel.openProject(profile.id); return }
        if (source?.open(path, info.godot ? "godot" : "folder")) panel.mode = ""
        else panel.report(Language.text("Proje açılamadı."))
    }
    function open(kind) {
        if (source?.open(path, kind)) panel.mode = ""
        else panel.report(Language.text("Proje açılamadı."))
    }
    function use(row) {
        if (row.kind === "session") {
            if (panel.promptNotifications?.openSession(row.entry.source, row.entry.session ?? "", row.entry.cwd ?? "")) panel.mode = ""
            else panel.report(Language.text("Oturum açılamadı."))
        } else if (row.kind === "task") {
            planner.setCompleted(row.entry.id, !row.entry.completed)
        } else if (row.kind === "shelf") {
            if (!panel.tools.useProjectShelfItem(path, row.entry.id)) return
            panel.mode = ""
            if (row.detail) panel.flash("clipboard", Language.text("Panoya alındı"), -1, "#a5edc5", 1600)
        } else if (library?.openRecentFile(row.entry.path)) {
            panel.mode = ""
        }
    }
    function add() {
        const text = entry.text.trim()
        if (!text) return
        const worked = asNote.selected ? panel.tools?.addProjectShelfItem(path, "note", text) : planner?.addProjectTask(text, path)
        if (!worked) { panel.report(Language.text("Kaydedilemedi.")); return }
        entry.clear()
        shelfRevision++
    }

    component Words: Text {
        color: page.panel.ink
        elide: Text.ElideRight
        textFormat: Text.PlainText
        font { family: page.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
    }

    ListView {
        objectName: "projectChoices"
        Layout.fillWidth: true
        Layout.preferredHeight: 30
        visible: page.projects.length > 1
        orientation: ListView.Horizontal
        spacing: 6
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: page.projects
        delegate: PanelButton {
            required property string modelData
            required property int index
            objectName: "projectChoice" + index
            height: 30
            text: modelData.split("/").pop()
            tipText: modelData
            tipEnabled: true
            selected: modelData === page.path
            onClicked: page.panel.chosenProject = modelData
        }
    }

    PanelCard {
        visible: page.path !== ""
        Layout.fillWidth: true
        Layout.preferredHeight: 78
        radius: Look.corner(18)
        ColumnLayout {
            anchors { left: parent.left; right: times.left; verticalCenter: parent.verticalCenter; leftMargin: 15; rightMargin: 10 }
            spacing: 3
            Words { objectName: "projectName"; Layout.fillWidth: true; text: page.name; font.pixelSize: Look.type(19) }
            Words {
                objectName: "projectState"
                Layout.fillWidth: true
                color: page.info.changes > 0 ? "#ff9f0a" : Look.quiet
                font.pixelSize: Look.captionSize
                text: page.info.exists === false ? Language.text("Klasör yerinde değil") : !page.info.branch ? page.path
                    : page.info.branch + " · " + (page.info.changes > 0 ? Language.text("%1 kaydedilmemiş değişiklik").arg(page.info.changes) : Language.text("hepsi kayıtlı"))
            }
            Words { Layout.fillWidth: true; visible: text !== ""; color: Look.quiet; font.pixelSize: Look.captionSize; font.weight: Font.Normal; text: page.info.commit ?? "" }
        }
        Column {
            id: times
            anchors { right: parent.right; rightMargin: 15; verticalCenter: parent.verticalCenter }
            spacing: 2
            Words { objectName: "projectToday"; anchors.right: parent.right; text: page.panel.durationText(page.spent(page.log?.entries)); font.pixelSize: Look.type(16) }
            Words { anchors.right: parent.right; color: Look.quiet; font.pixelSize: Look.type(10); text: Language.text("bugün") }
            Words { anchors.right: parent.right; color: Look.quiet; font.pixelSize: Look.type(10); text: Language.text("hafta: ") + page.panel.durationText(page.spent(page.week)) }
        }
    }

    RowLayout {
        visible: page.path !== ""
        Layout.fillWidth: true
        spacing: 7
        component Way: PanelButton {
            Layout.preferredWidth: 38
            Layout.preferredHeight: 38
            iconOnly: true
            quiet: false
        }
        PanelButton {
            objectName: "projectStart"
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            fontSize: 13
            symbol: "play"
            selected: true
            enabled: page.info.exists !== false && page.panel.layouts?.busy !== true
            text: Language.text("Çalışmaya başla")
            tipEnabled: true
            tipText: page.profile ? Language.text("“%1” düzeni açılır, pencereler yerine geçer").arg(page.profile.name)
                : Language.text("Kayıtlı düzen yok; proje açılır. Düzeni Profiller’den projeye bağlayabilirsin.")
            onClicked: page.start()
        }
        Way { objectName: "projectFolder"; symbol: "folder"; text: Language.text("Klasörü aç"); onClicked: page.open("folder") }
        Way { objectName: "projectTerminal"; symbol: "terminal"; text: Language.text("Terminal aç"); onClicked: page.open("terminal") }
        Way { objectName: "projectGodot"; visible: page.info.godot === true; symbol: "gamepad"; text: Language.text("Godot’ta aç"); onClicked: page.open("godot") }
        Way { symbol: "timer"; text: Language.text("25 dk odaklan"); onClicked: { page.panel.startFocusTimer(25); page.panel.mode = "" } }
        Way { symbol: "layouts"; text: Language.text("Profiller"); onClicked: page.panel.toggle("profiles", true) }
    }

    PanelCard {
        objectName: "projectAddon"
        visible: page.info.godot === true && page.info.addon === false
        Layout.fillWidth: true
        Layout.preferredHeight: 48
        RowLayout {
            anchors { fill: parent; leftMargin: 14; rightMargin: 8 }
            Words {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                font.pixelSize: Look.captionSize
                text: Language.text("Godot’ta dışa aktarma bitince ya da hata verince adada göster")
            }
            PanelButton {
                objectName: "projectAddonInstall"
                ground: Look.chip
                text: Language.text("Eklentiyi kur")
                onClicked: {
                    if (page.source.installGodotAddon(page.path))
                        page.panel.flash("check", Language.text("Kuruldu. Projeyi Godot’ta yeniden aç"), -1, "#a5edc5", 6000)
                    else
                        page.panel.flash("close", Language.text("Eklenti kurulamadı"), -1, "#ffad9d", 5000)
                }
            }
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        ListView {
            id: list
            objectName: "projectRows"
            anchors.fill: parent
            clip: true
            spacing: 5
            boundsBehavior: Flickable.StopAtBounds
            model: page.path ? page.rows : []
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: ItemDelegate {
                id: row
                required property var modelData
                required property int index
                readonly property bool done: modelData.kind === "task" && modelData.entry.completed === true
                objectName: "projectRow" + index
                width: ListView.view.width
                height: 36
                padding: 0
                hoverEnabled: true
                Accessible.name: modelData.text
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: page.use(modelData)
                background: PanelCard { radius: Look.controlRadius; hovered: row.hovered; focused: row.visualFocus }
                contentItem: Item {
                    Rectangle {
                        id: mark
                        visible: row.modelData.kind === "task"
                        anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                        width: 17; height: 17; radius: 5.5
                        color: row.done ? "#30d158" : "transparent"
                        border { width: row.done ? 0 : 1.5; color: Look.faint }
                        SymbolIcon { anchors.centerIn: parent; width: 12; height: 12; visible: row.done; name: "check"; ink: Look.ground }
                    }
                    SymbolIcon {
                        visible: !mark.visible
                        anchors.centerIn: mark
                        width: 17; height: 17
                        name: row.modelData.icon
                        ink: Look.soft
                    }
                    Words {
                        anchors { left: mark.right; leftMargin: 10; right: hint.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        text: row.modelData.text
                        color: row.done ? Look.quiet : page.panel.ink
                        font.strikeout: row.done
                    }
                    Words {
                        id: hint
                        anchors { right: parent.right; rightMargin: remove.visible ? 36 : 12; verticalCenter: parent.verticalCenter }
                        text: row.modelData.detail
                        color: Look.quiet
                        font.pixelSize: Look.type(10)
                    }
                    PanelButton {
                        id: remove
                        objectName: "projectRemove" + row.index
                        visible: (row.hovered || activeFocus) && ["task", "shelf"].includes(row.modelData.kind)
                        anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
                        width: 26; height: 26
                        iconOnly: true
                        iconSize: 13
                        symbol: "trash"
                        text: Language.text("Sil")
                        onClicked: {
                            if (row.modelData.kind === "task") page.planner.removeTask(row.modelData.entry.id)
                            else { page.panel.tools.removeProjectShelfItem(page.path, row.modelData.entry.id); page.shelfRevision++ }
                        }
                    }
                }
            }
        }
        ListFade { list: list; parent: list; z: 2 }
        EmptyState {
            anchors.centerIn: parent
            visible: list.count === 0
            symbol: page.path ? "note" : "folder"
            title: page.path ? Language.text("Bu projede görev ya da not yok.") : Language.text("Henüz proje bulunmadı.")
            hint: page.path ? "" : Language.text("Bir proje klasöründe çalışınca ya da bir profili projeye bağlayınca burada görünür.")
        }
    }

    RowLayout {
        visible: page.path !== ""
        Layout.fillWidth: true
        spacing: 7
        PanelTextField {
            id: entry
            objectName: "projectEntry"
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            placeholderText: asNote.selected ? Language.text("Bu projeye not") : Language.text("Bu projeye görev")
            Accessible.name: placeholderText
            onAccepted: page.add()
        }
        PanelButton {
            id: asNote
            objectName: "projectAsNote"
            Layout.preferredHeight: 34
            soft: true
            symbol: "note"
            iconSize: 14
            text: Language.text("Not")
            onClicked: { selected = !selected; entry.forceActiveFocus() }
        }
    }
}
