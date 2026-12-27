pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

// The whole machine: every temperature at the top, and below it one part in full.
ColumnLayout {
    id: pane
    required property var panel
    readonly property var source: panel.sensors
    readonly property var r: source?.readings ?? ({})
    readonly property bool ready: !!r.cpu
    readonly property var homeVolume: panel.homeVolume
    readonly property var cpu: r.cpu ?? ({})
    readonly property var gpus: Array.from(r.gpus ?? [])
    readonly property var ram: r.memory ?? ({})
    readonly property var disks: Array.from(r.disks ?? [])
    readonly property var fans: Array.from(r.fans ?? [])
    readonly property var others: Array.from(r.others ?? [])
    property string part: panel.systemPart || "cpu"
    readonly property var heaviest: Array.from(r.heaviest ?? [])
    // The last two minutes of every temperature, by its key.
    property var past: ({})
    spacing: 9

    Component.onCompleted: source?.watch(true)
    Component.onDestruction: { source?.watch(false); panel.systemPart = "" }

    function bytes(value) { return Language.locale().formattedDataSize(Math.max(0, value ?? 0), 1) }
    function speed(value) { return Language.text("%1/sn").arg(bytes(value)) }
    function percent(value) { return value >= 0 ? Math.round(value) + "%" : "–" }
    function clockRate(mhz) { return mhz >= 1000 ? Language.locale().toString(mhz / 1000, "f", 2) + " GHz" : Math.round(mhz) + " MHz" }
    function count(value) { return Language.locale().toString(Math.round(value), "f", 0) }
    // How near a temperature is to the point where the part protects itself.
    function heatTone(value, limit) { const room = (limit || 95) - value; return room <= 5 ? "#ff453a" : room <= 15 ? "#ff9f0a" : "#30d158" }
    readonly property var warmth: {
        const rows = []
        const add = (key, name, value, limit, part) => { if (value > 0) rows.push({ key, name, value, limit: limit || 95, part }) }
        add("cpu", Language.text("İşlemci"), cpu.temp, cpu.temps?.[0]?.limit, "cpu")
        gpus.forEach((card, index) => add("gpu" + index, gpus.length > 1 ? gpuShort(card) : Language.text("Ekran kartı"), card.temp, card.temps?.[0]?.limit, "gpu"))
        const warmDisks = disks.filter(disk => disk.temp > 0)
        warmDisks.forEach((disk, index) => add("disk" + disk.id, warmDisks.length > 1 ? "SSD " + (index + 1) : disk.spinning ? "HDD" : "SSD", disk.temp, disk.limit, "disk"))
        const sticks = Array.from(ram.sticks ?? [])
        sticks.forEach((stick, index) => add("ram" + index, sticks.length > 1 ? "RAM " + (index + 1) : "RAM", stick.temp, stick.limit, "ram"))
        return rows
    }
    function gpuShort(card) { return String(card.name).replace(/GeForce |AMD |Intel |Radeon | Laptop GPU/g, "").trim() || Language.text("Ekran kartı") }
    onRChanged: {
        const next = {}
        for (const row of warmth) next[row.key] = (past[row.key] ?? []).slice(-59).concat([row.value])
        past = next
    }

    component Words: Text {
        color: "#f5f5f7"
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font { family: pane.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold; features: ({ "tnum": 1 }) }
    }
    component Quiet: Words { color: Look.quiet; font.pixelSize: Look.captionSize; font.weight: Font.Medium }
    component Level: Rectangle {
        id: level
        property real share: 0
        property color tone: "#32ade6"
        implicitHeight: 5; radius: 2.5; color: Look.chip
        Rectangle { width: level.width * Math.max(0, Math.min(1, level.share)); height: level.height; radius: level.radius; color: level.tone }
    }
    // A name on the left, its value on the right; gone when the machine does not tell.
    component Fact: RowLayout {
        id: fact
        property string name: ""
        property string value: ""
        visible: value !== ""
        Layout.fillWidth: true
        Layout.preferredWidth: 100
        spacing: Look.gap
        Quiet { Layout.fillWidth: true; Layout.minimumWidth: 0; text: fact.name }
        Words { Layout.maximumWidth: fact.width * 0.72; text: fact.value; font.pixelSize: Look.captionSize }
    }
    component Heading: RowLayout {
        id: heading
        property string title: ""
        property string side: ""
        property color tone: "#f5f5f7"
        Layout.fillWidth: true
        Words { Layout.fillWidth: true; Layout.minimumWidth: 0; text: heading.title; font.pixelSize: Look.type(14); font.weight: Font.Bold }
        Words { text: heading.side; color: Look.stained ? "#f5f5f7" : heading.tone; font.pixelSize: Look.type(14); font.weight: Font.Bold }
    }
    component Box: PanelCard {
        id: box
        default property alias inside: column.data
        Layout.fillWidth: true
        implicitHeight: column.implicitHeight + 24
        ColumnLayout { id: column; anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 } spacing: 7 }
    }
    // Heat has no owner that could be read, so this says what it is: who works the two hot chips hardest.
    component Heaters: Box {
        visible: pane.heaviest.length > 0
        Heading { title: Language.text("En çok ısıtan uygulamalar") }
        RowLayout {
            Layout.fillWidth: true
            Quiet { Layout.fillWidth: true; Layout.minimumWidth: 0; text: Language.text("İşlemciyi ve ekran kartını en çok yoranlar") }
            Quiet { Layout.preferredWidth: 58; horizontalAlignment: Text.AlignRight; text: Language.text("İşlemci") }
            Quiet { Layout.preferredWidth: 58; horizontalAlignment: Text.AlignRight; text: Language.text("Grafik") }
        }
        Repeater {
            model: pane.heaviest.length
            RowLayout {
                id: heater
                required property int index
                readonly property var app: pane.heaviest[index] ?? ({ name: "", cpu: 0, gpu: 0 })
                objectName: "systemHeater" + index
                Layout.fillWidth: true
                spacing: 9
                AppBadge { Layout.preferredWidth: 20; Layout.preferredHeight: 20; app: heater.app.name; symbol: "windows"; tone: Look.quiet }
                Words { Layout.fillWidth: true; Layout.minimumWidth: 0; text: desktop.windowApp?.("", heater.app.name)?.name || heater.app.name; elide: Text.ElideMiddle }
                Words { Layout.preferredWidth: 58; horizontalAlignment: Text.AlignRight; text: "%" + Language.locale().toString(heater.app.cpu, "f", 1) }
                Words { Layout.preferredWidth: 58; horizontalAlignment: Text.AlignRight; text: heater.app.gpu >= 0.05 ? "%" + Language.locale().toString(heater.app.gpu, "f", 1) : "–"; color: heater.app.gpu >= 0.05 ? "#f5f5f7" : Look.faint }
            }
        }
    }
    component Curve: Canvas {
        id: curve
        property var points: []
        property color tone: "#30d158"
        implicitHeight: 34
        Layout.fillWidth: true
        visible: points.length > 2
        onPointsChanged: requestPaint()
        onWidthChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            if (points.length < 2) return
            // At least ten degrees high, so that a steady sensor does not look like a storm.
            const low = Math.min(...points), high = Math.max(...points), middle = (low + high) / 2, span = Math.max(10, high - low)
            const x = i => width - (points.length - 1 - i) * width / 59, y = v => height / 2 - (v - middle) / span * (height - 6)
            ctx.beginPath()
            points.forEach((v, i) => i ? ctx.lineTo(x(i), y(v)) : ctx.moveTo(x(i), y(v)))
            ctx.lineWidth = 1.6; ctx.strokeStyle = tone; ctx.lineJoin = "round"; ctx.stroke()
            ctx.lineTo(width, height); ctx.lineTo(x(0), height); ctx.closePath()
            ctx.fillStyle = Qt.alpha(tone, 0.13); ctx.fill()
        }
    }

    SectionHeading {
        panel: pane.panel; title: Language.text("Sistem"); Layout.fillWidth: true
        PanelButton {
            objectName: "systemProcesses"
            visible: pane.panel.processMonitor?.supported === true
            enabled: !pane.panel.safeMode && !pane.panel.presentationMode && pane.panel.tools?.clipboardPrivate !== true
            iconOnly: true; symbol: "terminal"; text: Language.text("Süreç listesi")
            Layout.preferredWidth: Look.controlHeight
            Layout.preferredHeight: Look.controlHeight
            onClicked: pane.panel.toggle("processes", true)
        }
    }
    Words { visible: !pane.ready && !(pane.part === "disk" && pane.homeVolume); text: pane.source ? Language.text("Ölçülüyor…") : Language.text("Sistem verileri henüz hazır değil."); color: Look.quiet }

    Grid {
        id: heats
        objectName: "systemHeats"
        visible: pane.warmth.length > 0
        Layout.fillWidth: true
        columns: Math.min(4, Math.max(1, pane.warmth.length))
        spacing: 6
        Repeater {
            model: pane.warmth.length
            Button {
                id: heat
                required property int index
                readonly property var row: pane.warmth[index] ?? ({ name: "", value: 0, limit: 95, part: "" })
                readonly property color tone: pane.heatTone(row.value, row.limit)
                objectName: "systemHeat" + index
                width: (heats.width - (heats.columns - 1) * heats.spacing) / heats.columns
                height: 56
                padding: 0
                hoverEnabled: true
                Accessible.name: row.name + " " + Math.round(row.value) + "°"
                onClicked: pane.part = row.part
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                background: PanelCard { stain: heat.row.limit - heat.row.value <= 5 ? "rust" : heat.row.limit - heat.row.value <= 15 ? "ochre" : "green"; radius: Look.corner(13); hovered: heat.hovered; focused: heat.visualFocus }
                contentItem: Item {
                    Quiet { x: 10; y: 8; width: parent.width - 20; text: heat.row.name }
                    Words { x: 10; y: 21; text: Math.round(heat.row.value) + "°"; font.pixelSize: Look.headingSize; font.weight: Look.heavy }
                    Level { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 10; rightMargin: 10; bottomMargin: 7 } height: 3; tone: Look.stained ? "#ffffff" : Look.lined && heat.tone.toString() === "#30d158" ? Look.spectrum[3 + heat.index % 3] : heat.tone; share: heat.row.value / heat.row.limit }
                }
                PanelToolTip { parent: heat; visible: heat.hovered; text: Language.text("Sınır %1°").arg(Math.round(heat.row.limit)) }
            }
        }
    }

    Quiet {
        objectName: "systemCooling"
        visible: pane.panel.coolFrom !== ""
        Layout.fillWidth: true
        color: "#f2c583"
        text: Language.text("Serinletiliyor: soğuyunca önceki güç profiline dönülecek")
    }
    SegmentRow {
        visible: pane.ready
        Layout.fillWidth: true
        chosen: pane.part
        options: [{ value: "cpu", name: "systemPart-cpu", label: Language.text("İşlemci") }, { value: "gpu", name: "systemPart-gpu", label: Language.text("Ekran kartı") },
            { value: "ram", name: "systemPart-ram", label: Language.text("Bellek") }, { value: "disk", name: "systemPart-disk", label: Language.text("Diskler") },
            { value: "more", name: "systemPart-more", label: Language.text("Diğer") }]
        onPicked: value => pane.part = value
    }

    ScrollView {
        id: scroll
        objectName: "systemScroll"
        visible: pane.ready || (pane.part === "disk" && pane.homeVolume !== null)
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        Loader {
            width: scroll.availableWidth
            sourceComponent: ({ cpu: cpuPart, gpu: gpuPart, ram: ramPart, disk: diskPart, more: morePart })[pane.part]
        }
    }

    Component {
        id: cpuPart
        ColumnLayout {
            spacing: Look.gap
            Box {
                Heading { objectName: "systemCpuName"; title: pane.cpu.name || Language.text("İşlemci"); side: pane.percent(pane.cpu.load ?? -1) }
                Level { Layout.fillWidth: true; share: (pane.cpu.load ?? 0) / 100 }
                Curve { points: pane.past.cpu ?? []; tone: pane.heatTone(pane.cpu.temp ?? 0, pane.cpu.temps?.[0]?.limit) }
                Repeater {
                    model: Array.from(pane.cpu.temps ?? [])
                    Fact { required property var modelData; name: Language.text("Sıcaklık") + (modelData.name ? " · " + modelData.name : ""); value: Language.locale().toString(modelData.value, "f", 1) + "°" }
                }
                Fact { name: Language.text("En yüksek hız"); value: pane.cpu.topMhz > 0 ? pane.clockRate(pane.cpu.topMhz) : "" }
                Fact { name: Language.text("Ortalama yük (1, 5, 15 dk)"); value: Array.from(pane.cpu.average ?? []).map(v => Language.locale().toString(v, "f", 2)).join(" · ") }
                Fact { name: Language.text("Hız yönetimi"); value: pane.cpu.governor ?? "" }
                Fact { name: Language.text("İş parçacığı"); value: pane.cpu.threads > 0 ? pane.count(pane.cpu.threads) : "" }
                Fact { name: Language.text("Açık kalma süresi"); value: pane.cpu.uptime > 0 ? pane.panel.durationText(pane.cpu.uptime) : "" }
            }
            Heaters {}
            Box {
                Heading { title: Language.text("Çekirdekler") }
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 18
                    rowSpacing: 6
                    Repeater {
                        model: (pane.cpu.cores ?? []).length
                        RowLayout {
                            id: core
                            required property int index
                            readonly property var now: pane.cpu.cores?.[index] ?? ({})
                            objectName: "systemCore" + index
                            Layout.fillWidth: true
                            Layout.preferredWidth: 100
                            spacing: 7
                            Quiet { Layout.preferredWidth: 15; text: core.index + 1 }
                            Level { Layout.fillWidth: true; share: core.now.load / 100; tone: core.now.load > 90 ? "#ff9f0a" : "#32ade6" }
                            Words { Layout.preferredWidth: 32; horizontalAlignment: Text.AlignRight; text: pane.percent(core.now.load ?? -1); font.pixelSize: Look.captionSize }
                            Quiet { Layout.preferredWidth: 56; horizontalAlignment: Text.AlignRight; text: core.now.mhz > 0 ? pane.clockRate(core.now.mhz) : ""; font.pixelSize: Look.type(10) }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: gpuPart
        ColumnLayout {
            spacing: Look.gap
            Words { visible: pane.gpus.length === 0; text: Language.text("Ekran kartı bilgisi alınamıyor."); color: Look.quiet }
            Heaters {}
            Repeater {
                model: pane.gpus.length
                Box {
                    id: gpu
                    required property int index
                    readonly property var card: pane.gpus[index] ?? ({})
                    Heading { objectName: "systemGpu" + gpu.index; title: gpu.card.name ?? ""; side: gpu.card.asleep ? Language.text("Uyuyor") : pane.percent(gpu.card.load ?? -1); tone: gpu.card.asleep ? Look.quiet : "#f5f5f7" }
                    Quiet { visible: gpu.card.asleep === true; Layout.fillWidth: true; wrapMode: Text.Wrap; text: Language.text("Kullanılmıyor. Pil harcamasın diye uyandırılmadı.") }
                    Level { visible: gpu.card.load >= 0; Layout.fillWidth: true; share: gpu.card.load / 100; tone: "#a970ff" }
                    Curve { points: pane.past["gpu" + gpu.index] ?? []; tone: pane.heatTone(gpu.card.temp ?? 0, gpu.card.temps?.[0]?.limit) }
                    Repeater {
                        model: Array.from(gpu.card.temps ?? [])
                        Fact {
                            required property var modelData
                            readonly property var names: ({ core: Language.text("Çekirdek sıcaklığı"), edge: Language.text("Çekirdek sıcaklığı"), junction: Language.text("En sıcak nokta"), mem: Language.text("Ekran belleği sıcaklığı") })
                            name: names[modelData.name] ?? Language.text("Sıcaklık")
                            value: Math.round(modelData.value) + "°" + (modelData.limit ? " / " + Math.round(modelData.limit) + "°" : "")
                        }
                    }
                    Fact { name: Language.text("Ekran belleği"); value: gpu.card.memoryTotal > 0 ? pane.bytes(gpu.card.memoryUsed) + " / " + pane.bytes(gpu.card.memoryTotal) : "" }
                    Level { visible: gpu.card.memoryTotal > 0; Layout.fillWidth: true; share: gpu.card.memoryUsed / gpu.card.memoryTotal; tone: "#a970ff" }
                    Fact { name: Language.text("Güç"); value: gpu.card.watts >= 0 ? Language.locale().toString(gpu.card.watts, "f", 1) + " W" + (gpu.card.wattsLimit > 0 ? " / " + Math.round(gpu.card.wattsLimit) + " W" : "") : "" }
                    Fact { name: Language.text("Çekirdek hızı"); value: gpu.card.mhz >= 0 ? pane.clockRate(gpu.card.mhz) + (gpu.card.topMhz > 0 ? " / " + pane.clockRate(gpu.card.topMhz) : "") : "" }
                    Fact { name: Language.text("Bellek hızı"); value: gpu.card.memoryMhz >= 0 ? pane.clockRate(gpu.card.memoryMhz) : "" }
                    Fact { name: Language.text("Fan"); value: gpu.card.fan >= 0 ? pane.percent(gpu.card.fan) : gpu.card.rpm >= 0 ? pane.count(gpu.card.rpm) + " rpm" : "" }
                    Fact { name: Language.text("Güç durumu"); value: gpu.card.state ?? "" }
                }
            }
        }
    }

    Component {
        id: ramPart
        ColumnLayout {
            spacing: Look.gap
            Box {
                Heading { title: pane.bytes(pane.ram.used) + " / " + pane.bytes(pane.ram.total); side: pane.percent(pane.ram.total > 0 ? 100 * pane.ram.used / pane.ram.total : -1) }
                Level { Layout.fillWidth: true; tone: "#ff9f0a"; share: pane.ram.used / Math.max(1, pane.ram.total) }
                Fact { name: Language.text("Kullanılabilir"); value: pane.bytes(pane.ram.available) }
                Fact { name: Language.text("Önbellek"); value: pane.bytes(pane.ram.cached) }
                Fact { name: Language.text("Takas"); value: pane.ram.swapTotal > 0 ? pane.bytes(pane.ram.swapUsed) + " / " + pane.bytes(pane.ram.swapTotal) : "" }
            }
            Heaters {}
            Repeater {
                model: (pane.ram.sticks ?? []).length
                Box {
                    id: stick
                    required property int index
                    readonly property var one: pane.ram.sticks?.[index] ?? ({})
                    Heading { objectName: "systemStick" + stick.index; title: Language.text("Modül %1").arg(stick.index + 1) + (stick.one.size > 0 ? " · " + Math.round(stick.one.size / 1073741824) + " GB" : ""); side: stick.one.temp > 0 ? Math.round(stick.one.temp) + "°" : ""; tone: pane.heatTone(stick.one.temp ?? 0, stick.one.limit) }
                    Curve { points: pane.past["ram" + stick.index] ?? []; tone: pane.heatTone(stick.one.temp ?? 0, stick.one.limit) }
                    Fact { name: Language.text("Sıcaklık sınırı"); value: stick.one.limit > 0 ? Math.round(stick.one.limit) + "°" : "" }
                    Fact { name: Language.text("Tür"); value: [stick.one.type, stick.one.speed > 0 ? stick.one.speed + " MT/s" : ""].filter(Boolean).join(" · ") }
                    Fact { name: Language.text("Model"); value: stick.one.model ?? "" }
                    Fact { name: Language.text("Yuva"); value: stick.one.place ?? "" }
                }
            }
            PanelButton { objectName: "systemMemoryApps"; Layout.preferredHeight: 32; text: Language.text("En çok bellek kullananlar"); symbol: "memory"; onClicked: pane.panel.showMetrics("system") }
        }
    }

    Component {
        id: diskPart
        ColumnLayout {
            spacing: Look.gap
            Box {
                objectName: "systemHomeVolume"
                visible: pane.homeVolume !== null
                Heading { title: Language.text("Ev dizininin bulunduğu disk") }
                Fact { objectName: "systemHomeFree"; name: Language.text("Kullanılabilir"); value: pane.homeVolume ? pane.bytes(pane.homeVolume.free) + " / " + pane.bytes(pane.homeVolume.total) : "" }
                Level { Layout.fillWidth: true; share: pane.homeVolume ? 1 - pane.homeVolume.free / pane.homeVolume.total : 0; tone: share > 0.95 ? "#ff453a" : "#32ade6" }
            }
            Repeater {
                model: pane.disks.length
                Box {
                    id: drive
                    required property int index
                    readonly property var disk: pane.disks[index] ?? ({})
                    readonly property var health: disk.health ?? ({})
                    Heading { objectName: "systemDisk" + drive.index; title: (drive.disk.model ?? "") + " · " + pane.bytes(drive.disk.size); side: drive.disk.temp > 0 ? Math.round(drive.disk.temp) + "°" : ""; tone: pane.heatTone(drive.disk.temp ?? 0, drive.disk.limit) }
                    Repeater {
                        model: Array.from(drive.disk.volumes ?? [])
                        ColumnLayout {
                            id: volume
                            required property var modelData
                            readonly property real used: modelData.total - modelData.free
                            Layout.fillWidth: true
                            spacing: Look.unit
                            Fact { name: volume.modelData.path + " · " + volume.modelData.kind; value: pane.bytes(volume.used) + " / " + pane.bytes(volume.modelData.total) }
                            Level { Layout.fillWidth: true; share: volume.used / volume.modelData.total; tone: share > 0.93 ? "#ff453a" : "#32ade6" }
                        }
                    }
                    Quiet { visible: (drive.disk.volumes ?? []).length === 0; text: Language.text("Bu disk şu an bağlı değil, doluluğu okunamıyor.") }
                    Curve { points: pane.past["disk" + drive.disk.id] ?? []; tone: pane.heatTone(drive.disk.temp ?? 0, drive.disk.limit) }
                    Repeater {
                        model: Array.from(drive.disk.temps ?? []).slice(1)
                        Fact { required property var modelData; name: Language.text("Sıcaklık") + (modelData.name ? " · " + modelData.name : ""); value: Math.round(modelData.value) + "°" }
                    }
                    Fact { name: Language.text("Okuma · yazma"); value: drive.disk.read >= 0 ? pane.speed(drive.disk.read) + " · " + pane.speed(drive.disk.write) : "" }
                    Fact { name: Language.text("Meşguliyet"); value: drive.disk.busy >= 0 ? pane.percent(drive.disk.busy) : "" }
                    Fact { objectName: "systemWear" + drive.index; name: Language.text("Kalan ömür"); value: drive.health.worn >= 0 ? pane.percent(Math.max(0, 100 - drive.health.worn)) : "" }
                    Fact { name: Language.text("Toplam yazılan"); value: drive.health.written >= 0 ? pane.bytes(drive.health.written) : "" }
                    Fact { name: Language.text("Çalışma süresi"); value: drive.health.hours >= 0 ? Language.text("%1 saat").arg(pane.count(drive.health.hours)) : "" }
                    Fact { name: Language.text("Açılış · ani kapanma"); value: drive.health.cycles >= 0 ? pane.count(drive.health.cycles) + " · " + pane.count(drive.health.unsafe ?? 0) : "" }
                    Fact { name: Language.text("Veri hatası"); value: drive.health.errors >= 0 ? pane.count(drive.health.errors) : "" }
                }
            }
            PanelButton { Layout.preferredHeight: 32; text: Language.text("Ne yer kaplıyor?"); symbol: "folder"; onClicked: pane.panel.toggle("disk", true) }
        }
    }

    Component {
        id: morePart
        ColumnLayout {
            spacing: Look.gap
            Box {
                visible: pane.fans.length > 0
                Heading { title: Language.text("Fanlar") }
                Repeater {
                    model: pane.fans
                    Fact {
                        required property var modelData
                        required property int index
                        name: ({ cpu_fan: Language.text("İşlemci fanı"), gpu_fan: Language.text("Ekran kartı fanı") })[modelData.name] || modelData.name || Language.text("Fan") + " " + (index + 1)
                        value: modelData.rpm > 0 ? pane.count(modelData.rpm) + " rpm" : Language.text("Duruyor")
                    }
                }
            }
            Box {
                visible: pane.others.length > 0
                Heading { title: Language.text("Diğer sıcaklıklar") }
                Repeater {
                    model: pane.others
                    Fact {
                        required property var modelData
                        name: (/^(mt7|iwl|ath|rtw)/.test(modelData.chip) ? "Wi-Fi" : modelData.chip === "acpitz" ? Language.text("Anakart") : modelData.chip) + (modelData.name ? " · " + modelData.name : "")
                        value: Math.round(modelData.value) + "°"
                    }
                }
            }
            Box {
                Heading { title: Language.text("Ağ ve pil") }
                Fact { name: Language.text("İndirme"); value: pane.panel.metrics.rxBytesPerSecond >= 0 ? pane.speed(pane.panel.metrics.rxBytesPerSecond) : "" }
                Fact { name: Language.text("Yükleme"); value: pane.panel.metrics.txBytesPerSecond >= 0 ? pane.speed(pane.panel.metrics.txBytesPerSecond) : "" }
                Fact { name: Language.text("Pil"); value: pane.panel.batteryPercent >= 0 ? pane.panel.batteryPercent + "%" : "" }
            }
        }
    }
}
