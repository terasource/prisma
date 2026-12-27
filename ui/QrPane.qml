pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

// A square code for a link or a text, to be read by a phone, and the way back: one read from the screen.
ColumnLayout {
    id: page
    required property var panel
    readonly property var tools: panel.screenTools
    readonly property bool link: /^https?:\/\/[^\s]+$/i.test(input.text.trim())
    property string image: ""
    spacing: 10
    function focusSearch() { input.forceActiveFocus(); input.selectAll() }
    Component.onCompleted: {
        input.text = panel.codeText || (tools?.clipboardText() ?? "")
        panel.codeText = ""
        draw()
    }
    function draw() { image = ""; if (input.text.trim()) tools?.drawCode(input.text.trim()) }
    Connections {
        target: page.tools
        ignoreUnknownSignals: true
        function onCodeDrawn(text, image) { if (text === input.text.trim()) page.image = image }
        function onCodeRead(text) { input.text = text; page.panel.codeText = "" }
    }
    SectionHeading { panel: page.panel; title: Language.text("Karekod"); Layout.fillWidth: true }
    PanelTextField {
        id: input
        objectName: "codeText"
        Layout.fillWidth: true
        maximumLength: 1200
        placeholderText: Language.text("Bağlantı ya da yazı")
        Accessible.name: placeholderText
        onTextChanged: drawing.restart()
        Timer { id: drawing; interval: 160; onTriggered: page.draw() }
    }
    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height); height: width
            radius: Look.corner(22)
            color: page.image ? "#ffffff" : Look.card
            Image {
                objectName: "codeImage"
                anchors { fill: parent; margins: 12 }
                source: page.image
                smooth: false
                fillMode: Image.PreserveAspectFit
            }
            Text {
                anchors { fill: parent; margins: 24 }
                visible: !page.image
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                text: Language.text("Yazdığın ya da kopyaladığın şey burada karekod olur. Telefonunla okut.")
                color: Look.quiet
                font { family: page.panel.typeface; pixelSize: Look.bodySize; weight: Font.Medium }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Look.gap
        PanelButton { objectName: "codeScan"; Layout.fillWidth: true; Layout.preferredWidth: 100; Layout.preferredHeight: 40; symbol: "scan"; iconSize: 16; iconInk: "#ff9f0a"; text: Language.text("Ekrandan oku"); onClicked: page.panel.readCode() }
        PanelButton { objectName: "codeCopy"; Layout.fillWidth: true; Layout.preferredWidth: 100; Layout.preferredHeight: 40; symbol: "clipboard"; iconSize: 16; iconInk: "#30d158"; text: Language.text("Kopyala"); enabled: input.text.trim() !== ""; onClicked: page.tools.copyPlain(input.text.trim()) }
        PanelButton { objectName: "codeOpen"; Layout.fillWidth: true; Layout.preferredWidth: 100; Layout.preferredHeight: 40; symbol: "globe"; iconSize: 16; iconInk: "#0a84ff"; text: Language.text("Bağlantıyı aç"); enabled: page.link; onClicked: { Qt.openUrlExternally(input.text.trim()); page.panel.mode = "" } }
    }
}
