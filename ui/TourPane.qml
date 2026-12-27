pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Layouts

// A short walk through what the panel can do and how to reach it.
Item {
    id: tour
    required property var panel
    property int step: 0
    readonly property var steps: [
        { symbol: "spark", title: Language.text("Prizma’ya hoş geldin"),
          text: Language.text("Ekranın üstündeki çentiğe imleci götür: müzik, bildirimler, ayarlar ve günün oradan açılır. Boş bir yere tıklamak kapatır.") },
        { symbol: "search", title: Language.text("Her şeyi tek yerden bul"), keys: [["Ctrl+Space", Language.text("Arama")]],
          text: Language.text("Uygulama, dosya, pencere ve hesap. “100 dolar”, “20 dk sonra su iç” ya da “proje” yazmayı dene.") },
        { symbol: "editor", title: Language.text("Kısayollar"), text: Language.text("Hepsi Meta+Shift ile başlar."),
          keys: [["V", Language.text("Pano geçmişi")], ["D", Language.text("Seçili metni çevir")], ["C", Language.text("Renk seç")],
              ["T", Language.text("Ekrandan yazı kopyala")], ["N", Language.text("Notlar")], ["R", Language.text("Ekran kaydı")]] },
        { symbol: "windows", title: Language.text("Alt bar senin"),
          text: Language.text("Sağ tık pencereyi yerleştirir, sürüklemek sıralar, dosya bırakmak o uygulamayla açar. Soldaki ince çizgiyi çekince boyu değişir.") },
        { symbol: "folder", title: Language.text("Proje sayfası"),
          text: Language.text("Bir projenin düzeni, süresi, görevleri, notları ve AI oturumları bir arada. Aramaya “proje” yaz ya da alt bardaki proje düğmesine sağ tıkla.") },
        { symbol: "bell", title: Language.text("Ada sana haber verir"),
          text: Language.text("AI oturumları, izin istekleri, render ve dışa aktarma, toplantılar ve şarkılar çentikte görünür. Neyin görüneceğini Ayarlar’dan seçersin.") }
    ]
    readonly property var current: steps[step]
    function move(by) {
        if (step + by >= steps.length) panel.mode = ""
        else step = Math.max(0, step + by)
    }
    focus: true
    Component.onCompleted: forceActiveFocus()
    Keys.onRightPressed: move(1)
    Keys.onLeftPressed: move(-1)
    Keys.onReturnPressed: move(1)

    ColumnLayout {
        anchors.fill: parent
        spacing: 9
        Item { Layout.fillHeight: true }
        IconBadge {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 58
            Layout.preferredHeight: 58
            symbol: tour.current.symbol
        }
        Text {
            objectName: "tourTitle"
            Layout.fillWidth: true
            Layout.topMargin: 4
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: tour.current.title
            color: "#f5f5f7"
            font { family: tour.panel.typeface; pixelSize: Look.type(21); weight: Look.heavy; letterSpacing: -0.4 }
        }
        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: tour.current.text
            color: Look.soft
            lineHeight: 1.2
            font { family: tour.panel.typeface; pixelSize: Look.type(13) }
        }
        GridLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 6
            visible: (tour.current.keys ?? []).length > 0
            columns: (tour.current.keys ?? []).length > 1 ? 2 : 1
            rowSpacing: 7
            columnSpacing: 18
            Repeater {
                model: tour.current.keys ?? []
                RowLayout {
                    id: shortcut
                    required property var modelData
                    spacing: 9
                    Rectangle {
                        Layout.preferredWidth: Math.max(27, key.implicitWidth + 16)
                        Layout.preferredHeight: 27
                        radius: Look.smallRadius
                        color: Look.chip
                        Text { id: key; anchors.centerIn: parent; text: shortcut.modelData[0]; color: "#f5f5f7"; font { family: tour.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold } }
                    }
                    Text { Layout.fillWidth: true; text: shortcut.modelData[1]; color: "#f5f5f7"; font { family: tour.panel.typeface; pixelSize: Look.bodySize } }
                }
            }
        }
        Item { Layout.fillHeight: true }
        RowLayout {
            Layout.fillWidth: true
            PanelButton {
                objectName: "tourBack"
                Layout.preferredWidth: 84
                Layout.preferredHeight: 34
                text: tour.step > 0 ? Language.text("Geri") : Language.text("Geç")
                onClicked: if (tour.step > 0) tour.move(-1); else tour.panel.mode = ""
            }
            Item { Layout.fillWidth: true }
            Row {
                spacing: 6
                Repeater {
                    model: tour.steps.length
                    Rectangle {
                        required property int index
                        width: index === tour.step ? 16 : 6; height: 6; radius: 3
                        color: index === tour.step ? "#f0efea" : "#48484b"
                    }
                }
            }
            Item { Layout.fillWidth: true }
            PanelButton {
                objectName: "tourNext"
                Layout.preferredWidth: 84
                Layout.preferredHeight: 34
                selected: true
                text: tour.step === tour.steps.length - 1 ? Language.text("Başla") : Language.text("İleri")
                onClicked: tour.move(1)
            }
        }
    }
}
