import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: page
    required property var panel
    readonly property var request: panel.approvals[0] ?? null
    // A question that appears under the pointer must not be answered by a click meant for something else.
    property bool armed: false
    onRequestChanged: { armed = false; arming.restart() }
    Timer { id: arming; interval: 700; running: true; onTriggered: page.armed = true }
    spacing: 9

    function answer(allow) {
        if (!armed || !request) return
        if (!panel.approvalSource.answer(request.id, allow))
            panel.report(Language.text("Cevap iletilemedi; oturumdan cevapla."))
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 9
        IconBadge { symbol: "claude"; tone: "#f2c583" }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: Language.text("Claude izin istiyor · %1").arg(page.request?.tool ?? "")
                color: page.panel.ink
                font { family: page.panel.typeface; pixelSize: Look.type(14); weight: Font.DemiBold }
            }
            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: [page.request?.project, page.request?.note].filter(Boolean).join(" · ")
                color: page.panel.muted
                font { family: page.panel.typeface; pixelSize: Look.captionSize }
            }
        }
        Text {
            visible: page.panel.approvals.length > 1
            text: "1/" + page.panel.approvals.length
            color: page.panel.muted
            font { family: page.panel.typeface; pixelSize: Look.captionSize }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: Look.corner(9)
        color: "#4a000000"
        border.color: "#1cffffff"
        ScrollView {
            anchors.fill: parent
            anchors.margins: 9
            clip: true
            contentWidth: availableWidth
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            TextEdit {
                persistentSelection: true
                EditorMenu {}
                objectName: "approvalDetail"
                width: parent.width
                readOnly: true
                selectByMouse: true
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.WrapAnywhere
                text: page.request?.detail ?? ""
                color: "#eceaf0"
                font { family: "monospace"; pixelSize: Look.captionSize }
            }
        }
    }
    Text {
        Layout.fillWidth: true
        visible: !!page.request && !page.request.complete
        wrapMode: Text.WordWrap
        text: Language.text("Tamamı gösterilemeyecek kadar uzun. İzin vermek için oturumu aç.")
        color: "#f2c583"
        font { family: page.panel.typeface; pixelSize: Look.captionSize }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 7
        PanelButton {
            text: Language.text("Oturumu aç")
            accent: page.panel.accent
            onClicked: {
                if (page.panel.promptNotifications?.openSession("Claude Code", page.request.session, page.request.cwd))
                    page.panel.mode = ""
                else
                    page.panel.report(Language.text("Oturum açılamadı."))
            }
        }
        Item { Layout.fillWidth: true }
        PanelButton {
            objectName: "approvalDeny"
            text: Language.text("Reddet")
            symbol: "close"
            iconInk: "#ffb3a7"
            accent: "#ff9d8f"
            enabled: page.armed
            onClicked: page.answer(false)
        }
        PanelButton {
            objectName: "approvalAllow"
            visible: page.request?.complete === true
            text: Language.text("Bu sefer izin ver")
            symbol: "check"
            iconInk: "#a5edc5"
            accent: "#8fe0b4"
            selected: enabled
            enabled: page.armed
            onClicked: page.answer(true)
        }
    }
}
