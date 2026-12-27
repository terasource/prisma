pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import "TaskTitles.js" as TaskTitles
import QtQuick.Controls
import QtQuick.Layouts

// The form owns only the local edit draft. CalendarPane owns the reviewed
// backend token, CAS checks, privacy lifecycle and actual save/cancel.
Dialog {
    id: eventEditDialog
    required property var review
    required property bool restricted
    required property color accent
    required property string validationMessage
    required property bool canSave
    property alias titleText: eventEditTitle.text
    property alias dateText: eventEditDate.text
    property alias startText: eventEditStart.text
    property alias endText: eventEditEnd.text
    property alias linkText: eventEditLink.text
    property alias failureText: eventEditFailure.text
    signal saveRequested()
    signal cancelRequested()
    function clearFields() {
        eventEditTitle.clear()
        eventEditDate.clear()
        eventEditStart.clear()
        eventEditEnd.clear()
        eventEditLink.clear()
        eventEditFailure.text = ""
    }
    component Field: PanelTextField {
        Layout.preferredHeight: 34
        font.pixelSize: Look.type(13)
    }
    objectName: "calendarEventEditorDialog"
    x: Math.max(0, Math.round((parent.width - width) / 2))
    y: Math.max(0, Math.round((parent.height - height) / 2))
    width: Math.min(344, parent.width)
    modal: true
    padding: Look.inset
    title: Language.text("Etkinliği düzenle")
    header: Item {
        implicitHeight: 36
        Text {
            anchors { fill: parent; leftMargin: Look.inset; rightMargin: Look.inset }
            verticalAlignment: Text.AlignVCenter
            text: eventEditDialog.title; color: Look.ink; elide: Text.ElideRight
            font { family: Look.family; pixelSize: Look.headingSize; weight: Font.DemiBold }
        }
    }
    background: PanelCard {
        radius: Look.outer(12); border.color: Look.hairline; border.width: 1
        // A modal editor cannot composite a translucent card over the
        // calendar's text and controls. Keep the same theme tone on an
        // opaque ground; the surrounding window may still use glass.
        color: Qt.tint(Look.ground, base)
    }
    onOpened: { eventEditTitle.forceActiveFocus(); eventEditTitle.selectAll() }
    contentItem: ColumnLayout {
        spacing: Look.gap
        Field {
            id: eventEditTitle
            objectName: "calendarEditTitle"
            Layout.fillWidth: true
            maximumLength: TaskTitles.limit("")
            placeholderText: Language.text("Etkinlik adı")
            Accessible.name: placeholderText
            onAccepted: eventEditDate.forceActiveFocus()
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: Look.gap
            ColumnLayout {
                Layout.fillWidth: true; Layout.minimumWidth: 96; spacing: 2
                Text { text: Language.text("Tarih"); color: Look.quiet; font { family: Look.family; pixelSize: Look.captionSize } }
                Field {
                    id: eventEditDate
                    objectName: "calendarEditDate"
                    Layout.fillWidth: true
                    maximumLength: 10; placeholderText: "YYYY-MM-DD"
                    Accessible.name: Language.text("Tarih")
                    onAccepted: eventEditStart.forceActiveFocus()
                }
            }
            ColumnLayout {
                Layout.preferredWidth: 72; Layout.minimumWidth: 62; spacing: 2
                Text { text: Language.text("Başlangıç"); color: Look.quiet; font { family: Look.family; pixelSize: Look.captionSize } }
                Field {
                    id: eventEditStart
                    objectName: "calendarEditStart"
                    Layout.fillWidth: true; maximumLength: 5; placeholderText: "09:00"
                    Accessible.name: Language.text("Başlangıç saati")
                    onAccepted: if (eventEditEnd.visible) eventEditEnd.forceActiveFocus(); else eventEditLink.forceActiveFocus()
                }
            }
            ColumnLayout {
                visible: !!eventEditDialog.review?.timed
                Layout.preferredWidth: 72; Layout.minimumWidth: 62; spacing: 2
                Text { text: Language.text("Bitiş"); color: Look.quiet; font { family: Look.family; pixelSize: Look.captionSize } }
                Field {
                    id: eventEditEnd
                    objectName: "calendarEditEnd"
                    Layout.fillWidth: true; maximumLength: 5; placeholderText: "10:00"
                    Accessible.name: Language.text("Bitiş saati")
                    onAccepted: eventEditLink.forceActiveFocus()
                }
            }
        }
        Text {
            text: Language.text(eventEditDialog.review?.timed ? "Bitiş aynı gün olmalı." : "Nokta etkinliği · bitiş saati yok.")
            color: Look.quiet; wrapMode: Text.WordWrap
            Layout.fillWidth: true
            font { family: Look.family; pixelSize: Look.captionSize }
        }
        Field {
            id: eventEditLink
            objectName: "calendarEditLink"
            Layout.fillWidth: true; maximumLength: 2000
            placeholderText: Language.text("Toplantı bağlantısı (isteğe bağlı)")
            Accessible.name: placeholderText
            onAccepted: eventEditDialog.saveRequested()
        }
        Text {
            visible: text !== ""
            Layout.fillWidth: true
            text: eventEditDialog.validationMessage
            color: Look.light ? "#963c25" : "#ffad9d"; wrapMode: Text.WordWrap
            font { family: Look.family; pixelSize: Look.captionSize }
        }
        Text {
            id: eventEditFailure
            visible: text !== ""; Layout.fillWidth: true
            color: Look.light ? "#963c25" : "#ffad9d"; wrapMode: Text.WordWrap
            font { family: Look.family; pixelSize: Look.captionSize }
        }
        RowLayout {
            Layout.fillWidth: true
            Item { Layout.fillWidth: true }
            PanelButton {
                objectName: "calendarEditCancel"
                text: Language.text("Vazgeç")
                onClicked: eventEditDialog.cancelRequested()
            }
            PanelButton {
                objectName: "calendarEditSave"
                enabled: eventEditDialog.canSave && !eventEditDialog.restricted
                accent: eventEditDialog.accent
                text: Language.text("Kaydet")
                onClicked: eventEditDialog.saveRequested()
            }
        }
    }
}
