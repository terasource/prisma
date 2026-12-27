pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import QtMultimedia

ColumnLayout {
    id: page
    required property var panel
    palette.window: Look.ground
    palette.base: "#0e0e10"
    palette.button: "#303035"
    palette.text: (Look.light ? Look.ink : "#efedf1")
    palette.buttonText: (Look.light ? Look.ink : "#efedf1")
    palette.windowText: (Look.light ? Look.ink : "#efedf1")
    palette.placeholderText: (Look.light ? Look.quiet : "#acaab1")
    palette.highlight: "#595664"
    palette.highlightedText: "#ffffff"

    readonly property var studio: typeof prizmaDeviceStudio === "undefined" ? null : prizmaDeviceStudio
    readonly property var audio: studio?.audio ?? ({})
    property int tab: panel.studioTab
    property bool phoneOnly: false
    property string shareDevice: ""
    readonly property bool live: panel.mode === (phoneOnly ? "phone" : "studio")
    spacing: 6

    function manifestDetail(status) {
        if (status === "present") return Language.text("Kayıt ve çalıştırılabilir köprü bulundu.")
        if (status === "invalid") return Language.text("Kayıt bulundu, köprü dosyası eksik veya kayıt geçersiz.")
        if (status === "missing") return Language.text("Kontrol edilen standart konumlarda kayıt yok.")
        return Language.text("Kurulum henüz kontrol edilmedi.")
    }

    function browserHostLabel(value) {
        if (value === "listening") return Language.text("Yerel köprü dinliyor")
        if (value === "stopped") return Language.text("Yerel köprü artık dinlemiyor")
        return Language.text("Canlı köprü görülmedi")
    }

    function integrationHealth() {
        const kwinReady = panel.layouts?.available === true
        const obsReady = studio?.obsReady === true
        const checks = panel.overview?.integrationChecks ?? ({})
        return [
            {name: "KWin", status: kwinReady ? Language.text("Bağlı") : Language.text("Kullanılamıyor"),
                detail: kwinReady ? Language.text("Prizma pencere düzeni köprüsü hazır.")
                    : Language.text("KWin servisi veya Prizma köprüsü hazır değil.")},
            {name: "OBS", status: obsReady ? Language.text("Bağlı") : Language.text("Hazır değil"),
                detail: studio?.obsState || Language.text("OBS WebSocket durumu alınamadı.")},
            {name: "Chrome / Chromium", status: browserHostLabel(checks.chromiumHost),
                detail: manifestDetail(checks.chromium) + " " + Language.text("Tarayıcı yanıtı ayrı doğrulanır.")},
            {name: "Firefox", status: browserHostLabel(checks.firefoxHost),
                detail: manifestDetail(checks.firefox) + " " + Language.text("Tarayıcı yanıtı ayrı doğrulanır.")},
            {name: "Kate", status: checks.kateConnection === "connected" ? Language.text("Bağlı")
                    : checks.kateConnection === "no-editor" ? Language.text("Kate açık değil")
                    : Language.text("Canlı bağlantı doğrulanmadı"),
                detail: checks.kateConnection === "connected" ? Language.text("Prizma eklentisi D-Bus’ta yanıt verdi.")
                    : checks.kateConnection === "no-response" ? Language.text("Açık Kate örneğinde Prizma eklentisi yanıt vermedi.")
                    : checks.kate === true ? Language.text("Standart konumda eklenti dosyası bulundu.")
                    : checks.kate === false ? Language.text("Kontrol edilen standart konumlarda eklenti dosyası yok.")
                    : Language.text("Kurulum henüz kontrol edilmedi.")}
        ]
    }

    function refresh() {
        if (!live) return
        if (tab === 4) panel.overview?.refreshIntegrationChecks()
        if (!studio) return
        if (tab === 0) studio.refreshAudio()
        if (tab === 3) studio.refreshPhones()
    }
    Component.onCompleted: refresh()
    onTabChanged: { studio?.stopMeter(); refresh() }
    onLiveChanged: { if (!live) studio?.stopMeter() }
    Component.onDestruction: studio?.stopMeter()
    Timer { interval: 2500; running: page.live && (page.tab === 0 || page.tab === 3 || page.tab === 4); repeat: true; onTriggered: page.refresh() }

    RowLayout {
        visible: !page.phoneOnly
        Layout.fillWidth: true
        Repeater {
            model: [Language.text("Ses"), Language.text("Kamera"), "OBS", Language.text("Telefon"), Language.text("Tanı")]
            PanelButton {
                required property int index
                required property string modelData
                text: modelData
                symbol: ["microphone", "picture", "play", "phone", "check"][index]
                selected: page.tab === index
                Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredHeight: 30
                onClicked: page.tab = index
            }
        }
    }
    ScrollView {
        id: scroll
        Layout.fillWidth: true; Layout.fillHeight: true
        contentWidth: availableWidth; clip: true
        ColumnLayout {
            width: scroll.availableWidth
            spacing: 7
            ColumnLayout {
                visible: page.tab === 0; Layout.fillWidth: true
                LabelText {
                    text: Language.text("Mikrofonu kullananlar · ") + ((page.audio.apps ?? []).join(", ") || (page.audio.available ? Language.text("Etkin akış yok") : Language.text("Ses hizmeti bekleniyor")))
                }
                Repeater {
                    model: [true, false]
                    RowLayout {
                        id: row
                        required property bool modelData
                        Layout.fillWidth: true
                        PanelComboBox {
                            Layout.fillWidth: true; Layout.minimumWidth: 0
                            textRole: "label"; valueRole: "name"
                            model: (row.modelData ? page.audio.inputs : page.audio.outputs) ?? []
                            currentIndex: model.findIndex(d => d.name === (row.modelData ? page.audio.input : page.audio.output))
                            displayText: currentText || (row.modelData ? Language.text("Mikrofon bulunamadı") : Language.text("Hoparlör bulunamadı"))
                            onActivated: page.studio.selectAudio(row.modelData, currentValue)
                        }
                        PanelButton {
                            iconOnly: true; text: row.modelData ? Language.text("Mikrofon sesini değiştir") : Language.text("Hoparlör sesini değiştir")
                            symbol: row.modelData ? "microphone" : "volume"
                            selected: (row.modelData ? page.audio.inputMuted : page.audio.outputMuted) ?? false
                            enabled: !!(row.modelData ? page.audio.input : page.audio.output)
                            onClicked: page.studio.muteAudio(row.modelData)
                        }
                    }
                }
                RowLayout {
                    PanelButton {
                        text: page.studio?.measuring ? Language.text("Testi durdur") : Language.text("Mikrofonu test et")
                        symbol: "microphone"; enabled: !!page.audio.input
                        onClicked: page.studio.measuring ? page.studio.stopMeter() : page.studio.startMeter()
                    }
                    PanelButton {
                        text: Language.text("Hoparlörü test et"); symbol: "volume"; enabled: !!page.audio.output
                        onClicked: page.studio.testSpeaker()
                    }
                }
                ProgressBar { visible: !!page.studio?.measuring; Layout.fillWidth: true; value: page.studio?.level ?? 0 }
            }
            Loader {
                Layout.fillWidth: true
                active: page.live && page.tab === 1
                visible: active
                sourceComponent: ColumnLayout {
                    id: cameraPane
                    MediaDevices { id: devices }
                    PanelComboBox {
                        id: cameras
                        Layout.fillWidth: true; model: devices.videoInputs; textRole: "description"
                        displayText: currentText || Language.text("Kamera bulunamadı")
                        onActivated: camera.stop()
                    }
                    Camera {
                        id: camera
                        cameraDevice: devices.videoInputs[cameras.currentIndex] ?? devices.defaultVideoInput
                    }
                    CaptureSession { camera: camera; videoOutput: video }
                    PanelButton {
                        text: camera.active ? Language.text("Önizlemeyi kapat") : Language.text("Kamerayı test et")
                        symbol: "picture"; enabled: cameras.count > 0
                        onClicked: camera.active ? camera.stop() : camera.start()
                    }
                    VideoOutput {
                        id: video; visible: camera.active
                        Layout.fillWidth: true; Layout.preferredHeight: 148
                        fillMode: VideoOutput.PreserveAspectFit
                    }
                    LabelText { visible: camera.errorString !== ""; text: camera.errorString }
                }
            }
            ColumnLayout {
                visible: page.tab === 2; Layout.fillWidth: true
                LabelText {
                    visible: !!page.studio?.streaming
                    readonly property int seconds: Math.max(0, Math.floor((page.panel.clock.getTime() - (page.studio?.liveSince ?? 0))/1000))
                    text: Language.text("● Canlı   ") + Math.floor(seconds/3600) + ":" + String(Math.floor(seconds/60)%60).padStart(2,"0") + ":" + String(seconds%60).padStart(2,"0")
                    color: "#a9e4c2"
                }
                LabelText { text: "OBS WebSocket · " + (page.studio?.obsState ?? "") }
                RowLayout {
                    Layout.fillWidth: true
                    SpinBox { id: port; from: 1; to: 65535; value: 4455; editable: true; enabled: !!page.studio && !page.studio.obsReady && !page.studio.obsConnecting }
                    PanelTextField { id: password; Layout.fillWidth: true; echoMode: TextInput.Password; placeholderText: Language.text("WebSocket parolası"); enabled: !!page.studio && !page.studio.obsReady && !page.studio.obsConnecting }
                }
                RowLayout {
                    PanelButton {
                        text: page.studio?.obsReady ? Language.text("Bağlantıyı kes")
                            : page.studio?.obsConnecting ? Language.text("İptal et") : Language.text("Bağlan")
                        symbol: "globe"
                        enabled: !!page.studio
                        onClicked: {
                            if (page.studio.obsReady || page.studio.obsConnecting) page.studio.disconnectObs()
                            else { page.studio.connectObs(port.value, password.text); password.clear() }
                        }
                    }
                    PanelButton { text: Language.text("OBS’yi aç"); symbol: "windows"; onClicked: page.studio.openObs() }
                }
                RowLayout {
                    PanelButton {
                        enabled: !!page.studio?.obsReady && page.studio.streamKnown && !page.studio.streamPending; symbol: "play"
                        text: page.studio?.streamPending ? Language.text("Yayın bekleniyor…") : page.studio?.streaming ? Language.text("Yayını durdur") : Language.text("Yayını başlat")
                        onClicked: page.studio.setObsOutput(true, !page.studio.streaming)
                    }
                    PanelButton {
                        enabled: !!page.studio?.obsReady && page.studio.recordKnown && !page.studio.recordPending; symbol: "picture"
                        text: page.studio?.recordPending ? Language.text("Kayıt bekleniyor…") : page.studio?.recording ? Language.text("Kaydı durdur") : Language.text("Kaydı başlat")
                        onClicked: page.studio.setObsOutput(false, !page.studio.recording)
                    }
                }
                PanelButton {
                    visible: !!page.studio?.obsReady && (!page.studio.streamKnown || !page.studio.recordKnown)
                    text: Language.text("OBS çıkış durumunu yeniden sorgula")
                    symbol: "refresh"
                    onClicked: page.studio.refreshObsOutputs()
                }
            }
            ColumnLayout {
                visible: page.tab === 3; Layout.fillWidth: true
                ColumnLayout {
                    objectName: "phoneIntro"
                    visible: page.phoneOnly && (page.studio?.phones ?? []).length === 0
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    Layout.bottomMargin: 10
                    spacing: 7
                    IconBadge { Layout.preferredWidth: 46; Layout.preferredHeight: 46; symbol: "phone" }
                    LabelText { text: Language.text("Telefonun bu bilgisayarın kumandası"); font.pixelSize: Look.type(17); font.weight: Look.heavy }
                    LabelText {
                        color: Look.soft
                        text: Language.text("Dokunmatik yüzey, müzik, sunum ve uygulama kısayolları telefonundan çalışır; dosyalar iki yöne de gider. Telefona ücretsiz KDE Connect’i kur, aynı Wi-Fi’ye bağlan ve aşağıdan eşleştir.")
                    }
                }
                LabelText { visible: text !== ""; text: page.studio?.phoneState ?? "" }
                Repeater {
                    model: page.studio?.phones ?? []
                    ColumnLayout {
                        id: phone
                        required property var modelData
                        Layout.fillWidth: true
                        LabelText { text: phone.modelData.name + (phone.modelData.reachable ? Language.text(" · Bağlı") : Language.text(" · Çevrimdışı")) }
                        Repeater {
                            model: [
                                {id:"kdeconnect_mousepad", name:Language.text("Telefonu dokunmatik yüzey olarak kullan")},
                                {id:"kdeconnect_mpriscontrol", name:Language.text("Telefondan medyayı denetle")},
                                {id:"kdeconnect_presenter", name:Language.text("Sunum kumandası")},
                                {id:"kdeconnect_runcommand", name:Language.text("Telefondan tanımlı uygulama kısayolları")}
                            ]
                            CheckBox {
                                required property var modelData
                                text: modelData.name
                                visible: phone.modelData.supported.includes(modelData.id)
                                enabled: phone.modelData.reachable
                                checked: phone.modelData.plugins.includes(modelData.id)
                                onClicked: page.studio.setPhonePlugin(phone.modelData.id, modelData.id, checked)
                            }
                        }
                        LabelText {
                            visible: phone.modelData.reachable
                            text: "Telefonda KDE Connect’i açıp bu bilgisayarı seçin. Etkinleştirdiğiniz kumandalar cihaz sayfasında görünür."
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: page.live && page.tab === 3 && phone.modelData.plugins.includes("kdeconnect_runcommand")
                            visible: status === Loader.Ready
                            readonly property string deviceId: phone.modelData.id
                            source: active ? "PhoneShortcuts.qml" : ""
                            onLoaded: item.deviceId = Qt.binding(() => deviceId)
                        }
                        PanelButton {
                            visible: phone.modelData.plugins.includes("kdeconnect_runcommand")
                            text: "KDE Connect kısayollarını düzenle"
                            symbol: "grid"
                            onClicked: page.studio.editPhoneShortcuts(phone.modelData.id)
                        }
                        RowLayout {
                            PanelButton {
                                text: Language.text("Çaldır"); symbol: "phone"
                                enabled: phone.modelData.plugins.includes("kdeconnect_findmyphone")
                                onClicked: page.studio.ring(phone.modelData.id)
                            }
                            PanelButton {
                                text: Language.text("Dosya gönder"); symbol: "folder"
                                enabled: phone.modelData.plugins.includes("kdeconnect_share")
                                onClicked: { page.shareDevice = phone.modelData.id; picker.open() }
                            }
                        }
                    }
                }
                PanelButton { text: Language.text("KDE Connect eşleştirme"); symbol: "phone"; onClicked: page.studio.openPhoneSettings() }
            }
            ColumnLayout {
                visible: page.tab === 4
                Layout.fillWidth: true
                spacing: Look.gap
                SectionHeading { panel: page.panel; title: Language.text("Entegrasyon durumu"); Layout.fillWidth: true }
                IntegrationSummaryPane {
                    panel: page.panel
                    active: page.live && page.tab === 4
                }
                Repeater {
                    model: page.tab === 4 ? page.integrationHealth() : []
                    delegate: ColumnLayout {
                        id: healthRow
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 2
                        LabelText {
                            text: healthRow.modelData.name + " · " + healthRow.modelData.status
                            font.weight: Font.DemiBold
                        }
                        LabelText {
                            text: healthRow.modelData.detail
                            color: page.panel.muted
                        }
                    }
                }
            }
            LabelText { visible: text !== ""; text: page.studio?.status ?? "" }
        }
    }
    FileDialog { id: picker; onAccepted: page.studio.share(page.shareDevice, selectedFile) }
    component LabelText: Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText; wrapMode: Text.WordWrap
        color: page.panel.ink; font.pixelSize: Look.bodySize
    }
}
