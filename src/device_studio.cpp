#include "device_studio.h"
#include <algorithm>
#include <QSignalBlocker>

#include <QCryptographicHash>
#include <QDateTime>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusReply>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSet>
#include <QStandardPaths>
#include <QTimer>
#include <QtConcurrentRun>
#include <QtEndian>
#include <cmath>

namespace {
QByteArray output(const QString &program, const QStringList &args)
{
    QProcess process;
    process.start(program, args);
    if (!process.waitForFinished(1800)) {
        process.kill();
        process.waitForFinished();
        return {};
    }
    return process.exitStatus() == QProcess::NormalExit && process.exitCode() == 0
        ? process.readAllStandardOutput() : QByteArray();
}

QStringList pipewireMicrophones()
{
    const auto objects = QJsonDocument::fromJson(output("pw-dump", {})).array();
    QMap<int, QString> apps;
    QSet<int> sources;
    QMultiMap<int, int> outgoing;
    for (const auto &item : objects) {
        const auto obj = item.toObject();
        const int id = obj.value("id").toInt();
        const auto info = obj.value("info").toObject();
        if (obj.value("type") == QStringLiteral("PipeWire:Interface:Link")) {
            if (info.value("state") == QStringLiteral("active"))
                outgoing.insert(info.value("output-node-id").toInt(), info.value("input-node-id").toInt());
            continue;
        }
        if (obj.value("type") != QStringLiteral("PipeWire:Interface:Node"))
            continue;
        const auto props = info.value("props").toObject();
        const auto kind = props.value("media.class").toString();
        if (kind.startsWith("Audio/Source"))
            sources.insert(id);
        if (kind == QStringLiteral("Stream/Input/Audio"))
            apps.insert(id, props.value("application.name").toString(props.value("node.name").toString()));
    }
    QStringList names;
    auto pending = sources.values();
    while (!pending.isEmpty()) {
        const int source = pending.takeLast();
        for (int dest : outgoing.values(source)) {
            if (sources.contains(dest))
                continue;
            sources.insert(dest);
            pending.append(dest);
            if (!apps.value(dest).isEmpty())
                names.append(apps.value(dest));
        }
    }
    return names;
}

QVariantMap readAudio()
{
    const auto all = QJsonDocument::fromJson(output("pactl", {"-f", "json", "list"})).object();
    const auto info = QJsonDocument::fromJson(output("pactl", {"-f", "json", "info"})).object();
    QVariantMap result{{"available", !all.isEmpty()}};
    QSet<int> microphoneIds;
    for (const bool input : {true, false}) {
        const auto devices = all.value(input ? "sources" : "sinks").toArray();
        const QString selected = info.value(input ? "default_source_name" : "default_sink_name").toString();
        QVariantList rows;
        for (const auto &value : devices) {
            const auto device = value.toObject();
            const auto name = device.value("name").toString();
            if (input && (name.endsWith(".monitor") ||
                          device.value("properties").toObject().value("device.class") == QStringLiteral("monitor")))
                continue;
            if (input)
                microphoneIds.insert(device.value("index").toInt());
            if (name == selected)
                result.insert(input ? "inputMuted" : "outputMuted", device.value("mute").toBool());
            rows.append(QVariantMap{{"name", name}, {"label", device.value("description").toString(name)}});
        }
        result.insert(input ? "input" : "output", selected);
        result.insert(input ? "inputs" : "outputs", rows);
    }
    QStringList names = pipewireMicrophones();
    QVariantList streams;
    QStringList engines;
    for (const auto &item : all.value("source_outputs").toArray()) {
        const auto stream = item.toObject();
        if (stream.value("corked").toBool() || !microphoneIds.contains(stream.value("source").toInt(-1)))
            continue;
        const auto properties = stream.value("properties").toObject();
        const auto binary = properties.value("application.process.binary").toString();
        streams.append(QVariantMap{{"index", stream.value("index").toInt()}, {"muted", stream.value("mute").toBool()},
            {"obsPid", binary == "obs" ? properties.value("application.process.id").toVariant().toUInt() : 0u},
            {"obsSource", binary == "obs" ? properties.value("media.name").toString() : QString()},
            {"name", binary.isEmpty() ? properties.value("application.name").toString() : binary}});
        const auto label = properties.value("application.name").toString();
        // Chromium-based programs all introduce themselves as their audio engine.
        if (label.startsWith("WEBRTC") && !binary.isEmpty()) {
            engines.append(label);
            names.append(binary);
            continue;
        }
        names.append(properties.value("application.name").toString(properties.value("media.name").toString("Ses istemcisi")));
    }
    for (const auto &engine : engines)
        names.removeAll(engine);
    names.removeDuplicates();
    names.sort(Qt::CaseInsensitive);
    result.insert("apps", names);
    result.insert("streams", streams);
    result.insert("players", DeviceStudio::players(all.value("sink_inputs").toArray()));
    return result;
}

QDBusMessage phoneQuery(const QString &path, const QString &interface, const QString &method,
                        const QVariantList &arguments = {})
{
    auto message = QDBusMessage::createMethodCall("org.kde.kdeconnect", path, interface, method);
    message.setArguments(arguments);
    return QDBusConnection::sessionBus().call(message, QDBus::Block, 1200);
}

QVariantMap readPhones()
{
    const QString root = "/modules/kdeconnect";
    const QString interface = "org.kde.kdeconnect.device";
    const QDBusReply<QStringList> ids(phoneQuery(root, "org.kde.kdeconnect.daemon", "devices", {false, true}));
    QVariantList phones;
    for (const auto &id : ids.value()) {
        const QString path = root + "/devices/" + id;
        const QDBusReply<QVariantMap> properties(phoneQuery(path, "org.freedesktop.DBus.Properties", "GetAll", {interface}));
        const auto details = properties.value();
        const bool reachable = details.value("isReachable").toBool();
        QStringList plugins;
        if (reachable)
            plugins = QDBusReply<QStringList>(phoneQuery(path, interface, "loadedPlugins")).value();
        phones.append(QVariantMap{{"id", id}, {"name", details.value("name", id)},
                                  {"reachable", reachable}, {"supported", details.value("supportedPlugins").toStringList()}, {"plugins", plugins}});
    }
    return {{"phones", phones}, {"state", !ids.isValid() ? QStringLiteral("KDE Connect hizmetine erişilemiyor.")
                                    : phones.isEmpty() ? QStringLiteral("Eşleştirilmiş cihaz yok.") : QString()}};
}

QByteArray digest64(const QByteArray &bytes)
{
    return QCryptographicHash::hash(bytes, QCryptographicHash::Sha256).toBase64();
}
}

DeviceStudio::DeviceStudio(QObject *parent)
    : QObject(parent), m_obsState(QStringLiteral("Bağlı değil"))
{
    connect(&m_meter, &QProcess::stateChanged, this, [this] { Q_EMIT meterChanged(); });
    connect(&m_meter, &QProcess::readyReadStandardOutput, this, [this] {
        QByteArray samples = m_partial + m_meter.readAllStandardOutput();
        const int bytes = samples.size() & ~1;
        m_partial = samples.mid(bytes);
        int peak = 0;
        for (int i = 0; i < bytes; i += 2)
            peak = qMax(peak, std::abs(int(qFromLittleEndian<qint16>(samples.constData() + i))));
        m_level = peak / 32768.0;
        Q_EMIT meterChanged();
    });
    connect(&m_meter, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            setStatus("Mikrofon testi için parec gerekli.");
    });
    connect(&m_meter, &QProcess::finished, this, [this](int code, QProcess::ExitStatus state) {
        m_level = 0;
        m_partial.clear();
        if (code != 0 && state == QProcess::NormalExit)
            setStatus(QString::fromUtf8(m_meter.readAllStandardError()).trimmed());
        Q_EMIT meterChanged();
    });
    m_obsHandshake.setSingleShot(true);
    m_obsHandshake.setInterval(3500);
    connect(&m_obsHandshake, &QTimer::timeout, this, [this] {
        failObs(QStringLiteral("timeout"), tr("OBS el sıkışması zaman aşımına uğradı."));
    });
    m_obsOutputTimer.setInterval(250);
    connect(&m_obsOutputTimer, &QTimer::timeout, this, &DeviceStudio::checkObsOutputDeadlines);
    connect(&m_socket, &QWebSocket::textMessageReceived, this, &DeviceStudio::obsMessage);
    connect(&m_socket, &QWebSocket::disconnected, this, [this] {
        if (m_obsConnection == u"disconnected") return;
        const int code = m_socket.closeCode();
        if (code == 4009)
            resetObs(QStringLiteral("auth-failed"), tr("OBS kimlik doğrulaması başarısız. Parolayı kontrol et."));
        else if (code == 4010)
            resetObs(QStringLiteral("incompatible"), tr("OBS WebSocket sürümü uyumlu değil."));
        else if (m_obsReady)
            resetObs(QStringLiteral("lost"), tr("OBS bağlantısı kesildi. Yeniden bağlanabilirsin."));
        else if (obsConnecting())
            resetObs(QStringLiteral("disconnected"), tr("OBS bağlantıyı hazır olmadan kapattı."));
    });
    connect(&m_socket, &QWebSocket::errorOccurred, this, [this](QAbstractSocket::SocketError error) {
        if (error == QAbstractSocket::RemoteHostClosedError)
            return; // disconnected() supplies the protocol close code.
        if (error == QAbstractSocket::ConnectionRefusedError)
            resetObs(QStringLiteral("refused"), tr("OBS bağlantıyı reddetti. WebSocket sunucusunu ve portu kontrol et."));
        else if (obsConnecting() || m_obsReady)
            failObs(QStringLiteral("socket-error"), tr("OBS WebSocket bağlantısı kurulamadı veya koptu."));
    });
}

DeviceStudio::~DeviceStudio()
{
    m_audioEvents.kill();
    m_audioEvents.waitForFinished(300);
    m_meter.disconnect(this);
    stopMeter();
    m_socket.disconnect(this);
    m_socket.abort();
}

void DeviceStudio::muteStream(int index, bool muted)
{
    // Serialize writes per stream so a slower mute cannot overtake an unmute.
    const bool busy = m_streamTargets.contains(index);
    m_streamTargets.insert(index, muted);
    if (busy) return;
    auto *process = new QProcess(this);
    auto done = [this, index, muted, process](bool ok) {
        process->deleteLater();
        const bool latest = m_streamTargets.take(index);
        if (latest != muted) {
            muteStream(index, latest);
            return;
        }
        if (!ok) setStatus(tr("Mikrofon durumu değiştirilemedi."));
        if (ok) {
            for (const auto &item : m_audio.value("streams").toList()) {
                const auto stream = item.toMap();
                const auto pid = stream.value("obsPid").toUInt();
                if (!pid || stream.value("index").toInt() != index) continue;
                auto event = QDBusMessage::createSignal("/Prizma/Microphone", "app.prizma.Microphone", "StreamChanged");
                event << pid << stream.value("obsSource").toString() << muted;
                QDBusConnection::sessionBus().send(event);
                break;
            }
        }
        if (m_audioBusy) m_audioAgain = true;
        else refreshAudio();
    };
    connect(process, &QProcess::errorOccurred, this, [done](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) done(false);
    });
    connect(process, &QProcess::finished, this, [done](int code, QProcess::ExitStatus status) {
        done(code == 0 && status == QProcess::NormalExit);
    });
    process->start("pactl", {"set-source-output-mute", QString::number(index), muted ? "1" : "0"});
}

void DeviceStudio::setPlayerVolume(const QVariantList &indexes, int percent)
{
    for (const auto &index : indexes)
        run("pactl", {"set-sink-input-volume", QString::number(index.toInt()), QString::number(qBound(0, percent, 100)) + "%"}, {});
}

void DeviceStudio::mutePlayer(const QVariantList &indexes, bool muted)
{
    for (const auto &index : indexes)
        run("pactl", {"set-sink-input-mute", QString::number(index.toInt()), muted ? "1" : "0"}, {});
}

QVariantList DeviceStudio::players(const QJsonArray &streams)
{
    QVariantList rows;
    for (const auto &item : streams) {
        const auto stream = item.toObject();
        const auto properties = stream.value("properties").toObject();
        const auto binary = properties.value("application.process.binary").toString();
        auto name = properties.value("application.name").toString(properties.value("node.name").toString());
        // Chromium-based programs all introduce themselves as their audio engine.
        if (name.isEmpty() || (name.startsWith("WEBRTC") && !binary.isEmpty()))
            name = binary;
        if (name.isEmpty() || properties.value("media.role").toString() == u"event")
            continue;
        int volume = 0;
        for (const auto &channel : stream.value("volume").toObject())
            volume = qMax(volume, qRound(channel.toObject().value("value").toDouble() * 100 / 65536));
        const bool muted = stream.value("mute").toBool();
        const auto key = name.toLower();
        const auto known = std::find_if(rows.begin(), rows.end(), [&key](const QVariant &row) { return row.toMap().value("key") == key; });
        if (known == rows.end()) {
            rows.append(QVariantMap{{"key", key}, {"name", name}, {"app", name}, {"volume", volume}, {"muted", muted},
                                    {"indexes", QVariantList{stream.value("index").toInt()}}});
            continue;
        }
        auto row = known->toMap();
        row["indexes"] = row.value("indexes").toList() << stream.value("index").toInt();
        row["volume"] = qMax(row.value("volume").toInt(), volume);
        row["muted"] = row.value("muted").toBool() && muted;
        *known = row;
    }
    std::stable_sort(rows.begin(), rows.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value("key").toString() < b.toMap().value("key").toString();
    });
    return rows;
}

// React when a device or a microphone stream appears instead of waiting for the next poll.
void DeviceStudio::followAudio()
{
    m_audioSettle.setSingleShot(true);
    m_audioSettle.setInterval(180);
    connect(&m_audioSettle, &QTimer::timeout, this, &DeviceStudio::refreshAudio);
    connect(&m_audioEvents, &QProcess::readyReadStandardOutput, this, [this] {
        QByteArray events;
        while (m_audioEvents.canReadLine()) events += m_audioEvents.readLine();
        if (events.contains(" on sink ") || events.contains(" on server "))
            Q_EMIT outputLevelChanged();
        if (events.contains(" on source ") || events.contains(" on server "))
            Q_EMIT inputLevelChanged(events.contains(" on server "));
        if (events.contains("source-output") || (m_mixing && events.contains("sink-input")) || events.contains("server") || events.contains("card"))
            m_audioSettle.start();
    });
    auto environment = QProcessEnvironment::systemEnvironment();
    environment.insert("LC_ALL", "C");
    m_audioEvents.setProcessEnvironment(environment);
    m_audioEvents.start(QStringLiteral("pactl"), {QStringLiteral("subscribe")});
}

void DeviceStudio::refreshAudio()
{
    if (m_audioBusy)
        return;
    m_audioBusy = true;
    auto *watch = new QFutureWatcher<QVariantMap>(this);
    connect(watch, &QFutureWatcherBase::finished, this, [this, watch] {
        m_audioBusy = false;
        if (m_audio != watch->result()) {
            m_audio = watch->result();
            Q_EMIT audioChanged();
        }
        watch->deleteLater();
        if (m_audioAgain) {
            m_audioAgain = false;
            refreshAudio();
        }
    });
    watch->setFuture(QtConcurrent::run(readAudio));
}

void DeviceStudio::refreshPhones()
{
    if (m_phonesBusy)
        return;
    m_phonesBusy = true;
    auto *watch = new QFutureWatcher<QVariantMap>(this);
    connect(watch, &QFutureWatcherBase::finished, this, [this, watch] {
        m_phonesBusy = false;
        const auto result = watch->result();
        const auto rows = result.value("phones").toList();
        const auto state = result.value("state").toString();
        if (m_phones != rows || m_phoneState != state) {
            m_phones = rows;
            m_phoneState = state;
            Q_EMIT phonesChanged();
        }
        watch->deleteLater();
    });
    watch->setFuture(QtConcurrent::run(readPhones));
}

void DeviceStudio::setStatus(const QString &message)
{
    m_status = message;
    Q_EMIT statusChanged();
}

void DeviceStudio::run(const QString &program, const QStringList &args, const QString &success)
{
    auto *process = new QProcess(this);
    connect(process, &QProcess::errorOccurred, this, [this, program, process](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            setStatus(program + " çalıştırılamadı.");
            process->deleteLater();
        }
    });
    connect(process, &QProcess::finished, this, [this, success, process, program](int code, QProcess::ExitStatus state) {
        const auto error = QString::fromUtf8(process->readAllStandardError()).trimmed();
        setStatus(code == 0 && state == QProcess::NormalExit ? success
                     : error.isEmpty() ? program + " işlemi başarısız." : error);
        if (program == "pactl")
            refreshAudio();
        process->deleteLater();
    });
    process->start(program, args);
}

void DeviceStudio::selectAudio(bool input, const QString &name)
{
    if (input)
        stopMeter();
    run("pactl", {input ? "set-default-source" : "set-default-sink", name}, "Varsayılan aygıt değiştirildi.");
}

void DeviceStudio::muteAudio(bool input)
{
    run("pactl", {input ? "set-source-mute" : "set-sink-mute",
                  input ? "@DEFAULT_SOURCE@" : "@DEFAULT_SINK@", "toggle"}, "Ses durumu değiştirildi.");
}

void DeviceStudio::startMeter()
{
    if (!measuring() && !m_audio.value("inputs").toList().isEmpty())
        m_meter.start("parec", {"--raw", "--format=s16le", "--rate=16000", "--channels=1", "--latency-msec=80",
                                "--client-name=Prizma", "--device=" + m_audio.value("input").toString()});
}

void DeviceStudio::stopMeter()
{
    if (measuring())
        m_meter.kill();
}

void DeviceStudio::testSpeaker()
{
    const auto tone = QStandardPaths::locate(QStandardPaths::GenericDataLocation, "sounds/freedesktop/stereo/audio-test-signal.oga");
    if (tone.isEmpty())
        setStatus("freedesktop ses teması bulunamadı.");
    else
        run("paplay", {"--device=" + m_audio.value("output").toString(), tone}, "Hoparlör testi tamamlandı.");
}

bool DeviceStudio::canPhone(const QString &id, const QString &plugin) const
{
    for (const auto &row : m_phones) {
        const auto phone = row.toMap();
        if (phone.value("id") == id && phone.value("reachable").toBool())
            return phone.value("plugins").toStringList().contains(plugin);
    }
    return false;
}

void DeviceStudio::setPhonePlugin(const QString &id, const QString &plugin, bool enabled)
{
    for (const auto &row : m_phones) {
        const auto phone = row.toMap();
        if (phone.value("id") != id || !phone.value("reachable").toBool() ||
            !phone.value("supported").toStringList().contains(plugin))
            continue;
        auto message = QDBusMessage::createMethodCall("org.kde.kdeconnect", "/modules/kdeconnect/devices/" + id,
            "org.kde.kdeconnect.device", "setPluginEnabled");
        message << plugin << enabled;
        auto *watch = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
        connect(watch, &QDBusPendingCallWatcher::finished, this, [this, watch] {
            if (watch->isError()) setStatus(watch->error().message());
            watch->deleteLater();
            refreshPhones();
        });
        return;
    }
}

void DeviceStudio::ring(const QString &id)
{
    if (canPhone(id, "kdeconnect_findmyphone"))
        run("kdeconnect-cli", {"--device", id, "--ring"}, "Çaldırma isteği gönderildi.");
}

void DeviceStudio::share(const QString &id, const QUrl &file)
{
    if (canPhone(id, "kdeconnect_share") && file.isLocalFile() && QFileInfo(file.toLocalFile()).isFile())
        run("kdeconnect-cli", {"--device", id, "--share", file.toLocalFile()}, "Dosya KDE Connect’e iletildi.");
    else
        setStatus("Dosyaya veya telefona erişilemiyor.");
}

QString DeviceStudio::phoneLaunchCommand(const QString &desktopId) const
{
    if (!desktopId.endsWith(".desktop") || desktopId.contains('/') || desktopId.startsWith('-'))
        return {};
    const auto launcher = QStandardPaths::findExecutable("gtk-launch");
    if (launcher.isEmpty())
        return {};
    auto quote = [](QString argument) {
        return "'" + argument.replace("'", "'\\''") + "'";
    };
    return quote(launcher) + " -- " + quote(desktopId);
}

void DeviceStudio::editPhoneShortcuts(const QString &deviceId)
{
    if (canPhone(deviceId, "kdeconnect_runcommand") &&
        !QProcess::startDetached("kdeconnect-app", {"--device", deviceId, "--plugin-config", "kdeconnect_runcommand"}))
        setStatus("Cihazın uygulama kısayolları açılamadı.");
}

void DeviceStudio::openPhoneSettings()
{
    if (!QProcess::startDetached("systemsettings", {"kcm_kdeconnect"}) &&
        !QProcess::startDetached("kdeconnect-app", {}))
        setStatus("KDE Connect açılamadı.");
}

void DeviceStudio::openObs()
{
    if (!QProcess::startDetached("obs", {}))
        setStatus("OBS Studio açılamadı.");
}

void DeviceStudio::resetObs(const QString &connection, const QString &state)
{
    m_obsHandshake.stop();
    m_obsOutputTimer.stop();
    m_password.clear();
    m_liveSince = 0;
    m_obsReady = m_recording = m_streaming = false;
    for (auto &output : m_outputs)
        output = {};
    m_obsConnection = connection;
    m_obsConnectionAt = QDateTime::currentMSecsSinceEpoch();
    m_obsState = state;
    Q_EMIT obsChanged();
}

void DeviceStudio::failObs(const QString &connection, const QString &state)
{
    {
        const QSignalBlocker silence(&m_socket);
        m_socket.abort();
    }
    resetObs(connection, state);
}

void DeviceStudio::connectObs(int port, const QString &password)
{
    if (port < 1 || port > 65535 || m_obsReady || obsConnecting())
        return;
    failObs(QStringLiteral("connecting"), tr("OBS’ye bağlanıyor…"));
    m_password = password;
    m_obsHandshake.start();
    m_socket.open(QUrl(QStringLiteral("ws://127.0.0.1:%1").arg(port)));
}

void DeviceStudio::disconnectObs()
{
    if (m_socket.state() == QAbstractSocket::ConnectedState) {
        resetObs(QStringLiteral("disconnected"), tr("Bağlı değil"));
        m_socket.close();
    } else {
        failObs(QStringLiteral("disconnected"), tr("Bağlı değil"));
    }
}

void DeviceStudio::refreshObsOutputs()
{
    if (!m_obsReady)
        return;
    for (int i = 0; i < 2; ++i)
        if (m_outputs[i].commandId.isEmpty() && m_outputs[i].statusId.isEmpty())
            queryObsOutput(i);
}

void DeviceStudio::readObsOutput(int index, bool active, qint64 duration)
{
    auto &output = m_outputs[index];
    output.known = true;
    if (!output.commandId.isEmpty() && output.requested == active)
        output.commandId.clear();
    if (index == 0) {
        m_recording = active;
        return;
    }
    const auto now = QDateTime::currentMSecsSinceEpoch();
    if (active && duration >= 0)
        m_liveSince = now - qMin(now, duration);
    else if (active && !m_streaming)
        m_liveSince = now;
    else if (!active)
        m_liveSince = 0;
    m_streaming = active;
}

void DeviceStudio::queryObsOutput(int index)
{
    auto &output = m_outputs[index];
    output.statusId = obsRequest(index == 0 ? QStringLiteral("GetRecordStatus") : QStringLiteral("GetStreamStatus"));
    output.statusDeadline = QDeadlineTimer(3500);
}

void DeviceStudio::checkObsOutputDeadlines()
{
    bool changed = false;
    for (int i = 0; i < 2; ++i) {
        auto &output = m_outputs[i];
        if (!output.statusId.isEmpty() && output.statusDeadline.hasExpired()) {
            output.statusId.clear();
            changed = true;
        }
        if (!output.commandId.isEmpty() && output.commandDeadline.hasExpired()) {
            output.commandId.clear();
            output.known = false;
            setStatus(tr("OBS işlemi doğrulanamadı; durum tekrar sorgulanıyor."));
            queryObsOutput(i);
            changed = true;
        }
    }
    if (changed)
        Q_EMIT obsChanged();
}

void DeviceStudio::obsMessage(const QString &message)
{
    const auto packet = QJsonDocument::fromJson(message.toUtf8()).object();
    const auto data = packet.value("d").toObject();
    const int operation = packet.value("op").toInt(-1);
    if (operation == 0 && m_obsConnection == u"connecting") {
        if (data.value("rpcVersion").toInt() < 1) {
            failObs(QStringLiteral("incompatible"), tr("OBS WebSocket sürümü uyumlu değil."));
            return;
        }
        QJsonObject identify{{"rpcVersion", 1}, {"eventSubscriptions", 64}};
        if (data.contains("authentication")) {
            const auto auth = data.value("authentication").toObject();
            const auto salt = auth.value("salt").toString();
            const auto challenge = auth.value("challenge").toString();
            if (salt.isEmpty() || challenge.isEmpty()) {
                failObs(QStringLiteral("protocol-error"), tr("OBS kimlik doğrulama verisi geçersiz."));
                return;
            }
            const auto secret = digest64(m_password.toUtf8() + salt.toUtf8());
            identify.insert("authentication", QString::fromLatin1(digest64(secret + challenge.toUtf8())));
        }
        m_password.clear();
        m_obsConnection = QStringLiteral("identifying");
        m_obsConnectionAt = QDateTime::currentMSecsSinceEpoch();
        m_obsState = tr("OBS kimliği doğrulanıyor…");
        m_socket.sendTextMessage(QString::fromUtf8(QJsonDocument(QJsonObject{{"op", 1}, {"d", identify}}).toJson(QJsonDocument::Compact)));
    } else if (operation == 2 && m_obsConnection == u"identifying") {
        if (data.value("negotiatedRpcVersion").toInt() != 1) {
            failObs(QStringLiteral("incompatible"), tr("OBS WebSocket sürümü uyumlu değil."));
            return;
        }
        m_obsHandshake.stop();
        m_obsReady = true;
        m_obsConnection = QStringLiteral("connected");
        m_obsConnectionAt = QDateTime::currentMSecsSinceEpoch();
        m_obsState = tr("OBS bağlı");
        queryObsOutput(0);
        queryObsOutput(1);
        m_obsOutputTimer.start();
    } else if (operation == 5 && m_obsReady) {
        const auto event = data.value("eventType").toString();
        const auto active = data.value("eventData").toObject().value("outputActive");
        if (active.isBool() && (event == u"RecordStateChanged" || event == u"StreamStateChanged")) {
            const int index = event == u"RecordStateChanged" ? 0 : 1;
            m_outputs[index].statusId.clear(); // A late status response must not overwrite a newer event.
            readObsOutput(index, active.toBool());
        }
    } else if (operation == 7 && m_obsReady) {
        const auto status = data.value("requestStatus").toObject();
        const auto id = data.value("requestId").toString();
        if (id.isEmpty())
            return;
        for (int i = 0; i < 2; ++i) {
            auto &output = m_outputs[i];
            if (id == output.commandId) {
                if (status.value("result").toBool()) {
                    queryObsOutput(i); // Confirmation is observed state, not request acceptance.
                } else {
                    output.commandId.clear();
                    setStatus(tr("OBS isteği başarısız (%1).").arg(status.value("code").toInt()));
                }
            } else if (id == output.statusId) {
                output.statusId.clear();
                const auto state = data.value("responseData").toObject();
                if (status.value("result").toBool() && state.value("outputActive").isBool())
                    readObsOutput(i, state.value("outputActive").toBool(), state.value("outputDuration").toInteger(-1));
            }
        }
    }
    Q_EMIT obsChanged();
}

QString DeviceStudio::obsRequest(const QString &type)
{
    const auto id = QString::number(++m_request);
    const QJsonObject request{{"requestType", type}, {"requestId", id}};
    m_socket.sendTextMessage(QString::fromUtf8(QJsonDocument(QJsonObject{{"op", 6}, {"d", request}}).toJson(QJsonDocument::Compact)));
    return id;
}

void DeviceStudio::setObsOutput(bool stream, bool active)
{
    auto &output = m_outputs[stream ? 1 : 0];
    if (!m_obsReady || !output.known || !output.commandId.isEmpty() || active == (stream ? m_streaming : m_recording))
        return;
    output.requested = active;
    output.commandDeadline = QDeadlineTimer(4000);
    output.commandId = obsRequest((active ? QStringLiteral("Start") : QStringLiteral("Stop")) + (stream ? "Stream" : "Record"));
    Q_EMIT obsChanged();
}
