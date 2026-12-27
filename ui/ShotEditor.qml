pragma ComponentBehavior: Bound
import QtQuick
import "."
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Dialogs
import Prizma
import "Language.js" as Language

// Drawing on a screenshot: arrows, frames, words, and squares over what should stay private.
Window {
    id: editor
    required property url file
    required property var panel
    readonly property color accent: "#f0efea"
    readonly property color glowTone: accent
    readonly property real glow: 0
    title: Language.text("Ekran görüntüsünü düzenle")
    color: "#0b0b0c"
    width: Math.min(Screen.desktopAvailableWidth * 0.86, Math.max(760, canvas.pictureSize.width / Screen.devicePixelRatio + 60))
    height: Math.min(Screen.desktopAvailableHeight * 0.88, Math.max(460, canvas.pictureSize.height / Screen.devicePixelRatio + 130))
    minimumWidth: 720; minimumHeight: 380
    property string tool: "arrow"
    property bool previewing: false
    property color ink: "#ff453a"
    property int weight: 2
    property var undone: []
    readonly property bool hasPixelation: Array.from(canvas.marks).some(mark => mark.kind === "blur")
    // In pixels of the picture, so a mark looks alike on a large and a small screenshot.
    readonly property real stroke: [3, 5, 8, 13][weight] * Math.max(0.6, Math.min(2, Math.max(canvas.pictureSize.width, 600) / 1600))
    function add(mark) { if (previewing || prizmaShots.blocked) return; undone = []; canvas.marks = Array.from(canvas.marks).concat([mark]) }
    function undo() { if (previewing || prizmaShots.blocked) return; const all = Array.from(canvas.marks); if (!all.length) return; undone = undone.concat([all.pop()]); canvas.marks = all }
    function redo() { if (previewing || prizmaShots.blocked || !undone.length) return; const rest = undone.slice(); const mark = rest.pop(); undone = rest; canvas.marks = Array.from(canvas.marks).concat([mark]) }
    function togglePreview() {
        if (prizmaShots.blocked || canvas.pictureSize.width <= 0) return
        words.finish()
        hand.points = []
        canvas.draft = ({})
        previewing = !previewing
    }
    function copy() { if (prizmaShots.blocked) return; words.finish(); if (canvas.copy()) { panel.flash("clipboard", Language.text("Panoya alındı"), -1, "#a5edc5", 1600); close() } }
    function savedCopy(saved) {
        if (String(saved)) { panel.flash("check", Language.text("Kaydedildi: %1").arg(decodeURIComponent(String(saved)).split("/").pop()), -1, "#a5edc5", 4000); close() }
        else panel.flash("close", Language.text("Kaydedilemedi"), -1, "#ffad9d", 4000)
    }
    function save() {
        if (prizmaShots.blocked) return
        words.finish()
        if (prizmaShots.temporaryCapture(file)) saveDialog.open()
        else savedCopy(canvas.save())
    }
    FileDialog {
        id: saveDialog
        title: Language.text("Kopyasını kaydet")
        fileMode: FileDialog.SaveFile
        nameFilters: ["PNG (*.png)"]
        defaultSuffix: "png"
        onAccepted: if (!prizmaShots.blocked) editor.savedCopy(canvas.saveAs(selectedFile))
    }
    Connections {
        target: prizmaShots
        function onBlockedChanged() { if (prizmaShots.blocked) { saveDialog.close(); words.clear(); words.visible = false; hand.points = []; canvas.draft = ({}) } }
        function onTemporaryCapturesChanged() {
            if (!editor.visible) saveDialog.close()
        }
    }
    Shortcut { sequences: [StandardKey.Undo]; enabled: !editor.previewing && !prizmaShots.blocked; onActivated: editor.undo() }
    Shortcut { sequences: [StandardKey.Redo]; enabled: !editor.previewing && !prizmaShots.blocked; onActivated: editor.redo() }
    Shortcut { sequences: [StandardKey.Save]; onActivated: editor.save() }
    Shortcut { sequences: [StandardKey.Copy]; enabled: !words.visible && !prizmaShots.blocked; onActivated: editor.copy() }
    Shortcut { sequence: "Escape"; onActivated: if (words.visible) { words.clear(); words.visible = false } else if (editor.previewing) editor.togglePreview(); else editor.close() }

    Rectangle {
        id: bar
        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 12 }
        width: tools.width + 16; height: 50
        transformOrigin: Item.Top
        scale: Math.min(1, (parent.width - 16) / width)
        radius: Look.outer(18)
        color: Look.ground
        border { width: 1; color: Look.raised }
        component Gap: Rectangle { anchors.verticalCenter: parent?.verticalCenter; width: 1; height: 20; color: Look.pressed }
        Row {
            id: tools
            anchors.centerIn: parent
            spacing: 5
            Repeater {
                model: [["arrow", "arrow", Language.text("Ok")], ["box", "box", Language.text("Çerçeve")], ["crop", "crop", Language.text("Kırp")], ["pen", "pencil", Language.text("Kalem")], ["marker", "marker", Language.text("Fosforlu")],
                    ["text", "text", Language.text("Yazı")], ["number", "number", Language.text("Numara")], ["blur", "blur", Language.text("Pikselleştir")], ["redact", "redact", Language.text("Opak karartma")]]
                PanelButton {
                    required property var modelData
                    objectName: "shotTool-" + modelData[0]
                    width: 36; height: 34
                    iconOnly: true; iconSize: 17
                    symbol: modelData[1]; text: modelData[2]
                    selected: editor.tool === modelData[0]
                    enabled: !editor.previewing && !prizmaShots.blocked
                    focusPolicy: Qt.NoFocus
                    onClicked: { words.finish(); editor.tool = modelData[0] }
                }
            }
            Gap {}
            Repeater {
                model: ["#ff453a", "#ffcc00", "#30d158", "#0a84ff", "#ffffff", "#141416"]
                Rectangle {
                    id: dot
                    required property string modelData
                    anchors.verticalCenter: parent?.verticalCenter
                    width: 24; height: 24; radius: 12
                    enabled: !editor.previewing && editor.tool !== "redact" && editor.tool !== "crop"
                    opacity: enabled ? 1 : 0.35
                    color: "transparent"
                    border { width: Qt.colorEqual(editor.ink, modelData) ? 2 : 0; color: "#f0efea" }
                    Rectangle { anchors.centerIn: parent; width: 16; height: 16; radius: Look.smallRadius; color: dot.modelData; border { width: 1; color: "#40ffffff" } }
                    TapHandler { onTapped: editor.ink = dot.modelData }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }
            Gap {}
            Repeater {
                model: 4
                Item {
                    id: thick
                    required property int index
                    anchors.verticalCenter: parent?.verticalCenter
                    width: 24; height: 28
                    enabled: !editor.previewing && editor.tool !== "redact" && editor.tool !== "crop"
                    opacity: enabled ? 1 : 0.35
                    Rectangle { anchors.centerIn: parent; width: 5 + thick.index * 4; height: width; radius: width / 2; color: editor.weight === thick.index ? "#f0efea" : "#6b6b70" }
                    TapHandler { onTapped: editor.weight = thick.index }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }
            Gap {}
            PanelButton { objectName: "shotUndo"; width: 36; height: 34; iconOnly: true; iconSize: 17; symbol: "undo"; text: Language.text("Geri al"); enabled: !editor.previewing && !prizmaShots.blocked && canvas.marks.length > 0; focusPolicy: Qt.NoFocus; onClicked: editor.undo() }
            PanelButton { objectName: "shotRedo"; width: 36; height: 34; iconOnly: true; iconSize: 17; symbol: "redo"; text: Language.text("Yinele"); enabled: !editor.previewing && !prizmaShots.blocked && editor.undone.length > 0; focusPolicy: Qt.NoFocus; onClicked: editor.redo() }
            PanelButton { objectName: "shotSave"; height: 34; text: Language.text("Kopyasını kaydet"); focusPolicy: Qt.NoFocus; onClicked: editor.save() }
            PanelButton { objectName: "shotCopyAll"; height: 34; text: Language.text("Kopyala"); selected: true; focusPolicy: Qt.NoFocus; onClicked: editor.copy() }
        }
    }
    Item {
        id: desk
        anchors { fill: parent; topMargin: 74; bottomMargin: 48; margins: 18 }
        readonly property size dimensions: editor.previewing ? canvas.exportSize : canvas.pictureSize
        readonly property real fit: dimensions.width > 0 && dimensions.height > 0
            ? Math.min(1 / Screen.devicePixelRatio * (dimensions.width < 500 ? 2 : 1), width / dimensions.width, height / dimensions.height) : 1
        ShotCanvas {
            id: canvas
            objectName: "shotCanvas"
            anchors.centerIn: parent
            source: editor.file
            enabled: !prizmaShots.blocked
            visible: !prizmaShots.blocked
            exportPreview: editor.previewing
            width: Math.max(0, desk.dimensions.width * desk.fit)
            height: Math.max(0, desk.dimensions.height * desk.fit)
            MouseArea {
                id: hand
                anchors.fill: parent
                enabled: !editor.previewing && !prizmaShots.blocked
                cursorShape: editor.tool === "text" ? Qt.IBeamCursor : Qt.CrossCursor
                property var points: []
                function mark() { return { kind: editor.tool, color: String(editor.ink), size: editor.stroke, points: points, text: "" } }
                onPressed: mouse => {
                    const x = mouse.x / desk.fit, y = mouse.y / desk.fit
                    if (editor.tool === "text") { words.finish(); words.place(x, y); return }
                    points = [x, y]
                    if (editor.tool === "number") {
                        const count = Array.from(canvas.marks).filter(entry => entry.kind === "number").length
                        editor.add(Object.assign(mark(), { text: String(count + 1) }))
                        points = []
                    }
                }
                onPositionChanged: mouse => {
                    if (!points.length) return
                    const x = Math.max(0, Math.min(canvas.pictureSize.width, mouse.x / desk.fit)), y = Math.max(0, Math.min(canvas.pictureSize.height, mouse.y / desk.fit))
                    points = ["pen", "marker"].includes(editor.tool) ? points.concat([x, y]) : [points[0], points[1], x, y]
                    canvas.draft = mark()
                }
                onReleased: {
                    // A mere click draws nothing with a tool that needs a distance.
                    if (points.length >= 4 && (["pen", "marker"].includes(editor.tool) || Math.hypot(points[2] - points[0], points[3] - points[1]) > 4)) editor.add(mark())
                    points = []
                    canvas.draft = ({})
                }
                onCanceled: { points = []; canvas.draft = ({}) }
            }
            TextArea {
                persistentSelection: true
                EditorMenu {}
                id: words
                objectName: "shotWords"
                visible: false
                property real atX: 0
                property real atY: 0
                function place(x, y) { atX = x; atY = y; clear(); visible = true; forceActiveFocus() }
                function finish() {
                    if (visible && text.trim()) editor.add({ kind: "text", color: String(editor.ink), size: editor.stroke, points: [atX, atY], text: text })
                    clear()
                    visible = false
                }
                x: atX * desk.fit; y: atY * desk.fit
                padding: 0
                color: editor.ink
                font { family: Look.family; pixelSize: Math.max(8, Math.round(editor.stroke * 5) * desk.fit); weight: Font.Bold }
                background: Rectangle { anchors { fill: parent; margins: -6 } radius: Look.smallRadius; color: "#40000000"; border { width: 1; color: "#80ffffff" } }
                Keys.onReturnPressed: event => { if (event.modifiers & Qt.ShiftModifier) event.accepted = false; else finish() }
            }
        }
    }
    Item {
        id: exportFooter
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 18; rightMargin: 18; bottomMargin: 10 }
        height: 32
        Text {
            objectName: "shotExportStatus"
            anchors { left: parent.left; right: dimensionsText.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            elide: Text.ElideRight
            textFormat: Text.PlainText
            color: editor.tool === "blur" || editor.hasPixelation ? "#f0c580" : "#d8d8dd"
            font { family: Look.family; pixelSize: Look.captionSize }
            text: editor.previewing && editor.hasPixelation ? Language.text("Çıktı önizlemesi") + " · " + Language.text("Pikselleştirme gizlilik garantisi vermez")
                : Language.text(editor.previewing ? "Çıktı önizlemesi" : editor.tool === "blur" || editor.hasPixelation
                    ? "Pikselleştirme gizlilik garantisi vermez" : editor.tool === "redact"
                    ? "Opak karartma · sürükleyerek alan seç" : "Çıktı")
        }
        Text {
            id: dimensionsText
            objectName: "shotExportDimensions"
            anchors { right: previewButton.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
            color: "#d8d8dd"
            font { family: Look.family; pixelSize: Look.captionSize; weight: Font.DemiBold }
            text: Math.max(0, canvas.exportSize.width) + " × " + Math.max(0, canvas.exportSize.height) + " px"
        }
        PanelButton {
            id: previewButton
            objectName: "shotPreviewExport"
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            height: 30
            text: Language.text(editor.previewing ? "Düzenlemeye dön" : "Çıktıyı önizle")
            symbol: editor.previewing ? "back" : "picture"
            selected: editor.previewing
            enabled: !prizmaShots.blocked && canvas.pictureSize.width > 0
            focusPolicy: Qt.NoFocus
            onClicked: editor.togglePreview()
        }
    }

}
