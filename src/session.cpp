#include "session.h"
#include "media_source.h"
#include <QtConcurrentRun>
#include <QFutureWatcher>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDateTime>
#include <QFileInfo>
#include <QMap>
#include <QProcessEnvironment>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>

#include <memory>
#include <algorithm>
#include <QSocketNotifier>
#include <QFile>
#include <QDir>
#include <fcntl.h>
#include <unistd.h>
#include <linux/hidraw.h>
#include <sys/ioctl.h>

namespace {
const auto sink = QStringLiteral("@DEFAULT_AUDIO_SINK@");
const auto source = QStringLiteral("@DEFAULT_AUDIO_SOURCE@");
const auto playerInterface = QStringLiteral("org.mpris.MediaPlayer2.Player");
const auto playerPath = QStringLiteral("/org/mpris/MediaPlayer2");
const auto getVolume = QStringList{QStringLiteral("get-volume"), sink};
const auto volumePattern = QRegularExpression(QStringLiteral(R"(Volume:\s+([\d.]+)(\s+\[MUTED\])?)"));
const auto brightnessService = QStringLiteral("org.kde.ScreenBrightness");
const auto brightnessRoot = QStringLiteral("/org/kde/ScreenBrightness");
const auto brightnessInterface = QStringLiteral("org.kde.ScreenBrightness.Display");
const auto propertiesInterface = QStringLiteral("org.freedesktop.DBus.Properties");

QString executable(bool live, const QString &name)
{
    return live ? QStandardPaths::findExecutable(name) : QString();
}
}

PanelSession::PanelSession(bool live)
    : m_wpctl(executable(live, QStringLiteral("wpctl")))
    , m_nmcli(executable(live, QStringLiteral("nmcli")))
    , m_bluetoothctl(executable(live, QStringLiteral("bluetoothctl")))
    , m_brightnessctl(executable(live, QStringLiteral("brightnessctl")))
    , m_powerprofilesctl(executable(live, QStringLiteral("powerprofilesctl")))
    , m_kdeConnect(executable(live, QStringLiteral("kdeconnect-app")))
    , m_live(live)
{
    m_devices.insert(QStringLiteral("phoneReady"), !m_kdeConnect.isEmpty());
    auto audioEnvironment = QProcessEnvironment::systemEnvironment();
    audioEnvironment.insert(QStringLiteral("LC_ALL"), QStringLiteral("C"));
    m_audio.setProcessEnvironment(audioEnvironment);
    connect(&m_audio, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        const bool success = status == QProcess::NormalExit && code == 0;
        if (m_audioUpdate) {
            m_audioUpdate = false;
            if (!success) {
                Q_EMIT actionFailed(tr("Ses ayarı değiştirilemedi."));
            }
            if (m_pendingAudio.isEmpty()) {
                startAudio(getVolume);
            } else {
                startAudio(m_pendingAudio.dequeue(), true);
            }
            return;
        }

        const auto match = volumePattern.match(QString::fromUtf8(m_audio.readAllStandardOutput()));
        const bool ready = success && match.hasMatch();
        const int volume = ready ? qRound(match.captured(1).toDouble() * 100) : 0;
        const bool muted = ready && !match.captured(2).isEmpty();
        if (ready != m_audioReady || volume != m_volume || muted != m_muted) {
            const bool notify = ready && m_audioReady;
            m_audioReady = ready;
            m_volume = volume;
            m_muted = muted;
            Q_EMIT audioChanged();
            if (notify) Q_EMIT volumeFeedback(volume, muted);
        }
        if (!m_pendingAudio.isEmpty()) {
            startAudio(m_pendingAudio.dequeue(), true);
        } else if (m_volumeAgain) {
            refreshVolume();
        }
    });
    connect(&m_audio, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart) {
            return;
        }
        if (m_audioUpdate) {
            Q_EMIT actionFailed(tr("Ses denetimi başlatılamadı."));
        }
        m_audioUpdate = false;
        m_audioReady = false;
        Q_EMIT audioChanged();
    });

    refreshMetrics();
    if (m_live) {
        auto *headsets = new QTimer(this);
        connect(headsets, &QTimer::timeout, this, &PanelSession::watchHeadset);
        headsets->start(5000);
        watchHeadset();
        m_micDelay.setSingleShot(true);
        m_micDelay.setInterval(35);
        connect(&m_micDelay, &QTimer::timeout, this, &PanelSession::refreshMicrophone);
        connect(&m_micMonitor, &QProcess::readyReadStandardOutput, this, [this] {
            while (m_micMonitor.canReadLine())
                if (m_micMonitor.readLine().contains("Capture Switch")) microphoneEvent();
        });
        const auto monitor = QStandardPaths::findExecutable("alsactl");
        const auto buffer = QStandardPaths::findExecutable("stdbuf");
        if (!monitor.isEmpty() && !buffer.isEmpty())
            m_micMonitor.start(buffer, {"-oL", monitor, "monitor"});
        microphoneEvent(true);
        for (const auto &signal : {"DisplayAdded", "DisplayRemoved", "BrightnessRangeChanged"})
            QDBusConnection::sessionBus().connect(brightnessService, brightnessRoot, brightnessService,
                QString::fromLatin1(signal), this, SLOT(refreshBrightness()));
        auto *refresh = new QTimer(this);
        connect(refresh, &QTimer::timeout, this, [this] {
            startAudio(getVolume);
            refreshMedia();
            refreshMetrics();
        });
        refresh->start(2000);
        // Track changes and pauses show at once; the timer covers players that do not announce them.
        QDBusConnection::sessionBus().connect({}, playerPath, propertiesInterface, QStringLiteral("PropertiesChanged"),
                                              this, SLOT(playerChanged()));
        QTimer::singleShot(0, this, [this] {
            startAudio(getVolume);
            refreshMedia();
        });
    } else {
        QTimer::singleShot(200, this, &PanelSession::refreshMetrics);
    }
}

void PanelSession::refreshMetrics()
{
    const auto metrics = m_system.read();
    if (metrics != m_metrics) {
        m_metrics = metrics;
        Q_EMIT metricsChanged();
    }
}

void PanelSession::watchHeadset()
{
    if (m_headsetConnected) return;
    const QDir devices("/dev/input/by-id");
    for (const auto &name : devices.entryList({"usb-Logitech_G733_Gaming_Headset-*-hidraw"}, QDir::System | QDir::Files)) {
        const auto path = devices.filePath(name);
        const int fd = ::open(QFile::encodeName(path).constData(), O_RDONLY | O_NONBLOCK | O_CLOEXEC);
        if (fd < 0) continue;
        hidraw_devinfo info{};
        if (ioctl(fd, HIDIOCGRAWINFO, &info) < 0 || info.vendor != 0x046d || info.product != 0x0ab5) {
            ::close(fd);
            continue;
        }
        m_headsetConnected = true;
        auto *watch = new QSocketNotifier(fd, QSocketNotifier::Read, this);
        connect(watch, &QObject::destroyed, [fd] { ::close(fd); });
        // The interrupt packet is identical in both directions. GET_REPORT
        // returns the latched mute bit, including changes while Prizma was away.
        const auto refresh = [this, fd](bool notify) {
            unsigned char state[] = {0x08, 0};
            if (ioctl(fd, HIDIOCGINPUT(2), state) != 2 || state[0] != 0x08
                || (state[1] != 0x10 && state[1] != 0x11)) return;
            const bool muted = state[1] == 0x11;
            if (m_headsetMuted == muted) return;
            m_headsetMuted = muted;
            Q_EMIT headsetMutedChanged();
            if (notify) Q_EMIT microphoneFeedback(muted);
        };
        refresh(false);
        auto *retry = new QTimer(watch);
        retry->setSingleShot(true);
        connect(retry, &QTimer::timeout, watch, [refresh] { refresh(true); });
        connect(watch, &QSocketNotifier::activated, this, [this, watch, fd, refresh, retry] {
            unsigned char report[128];
            for (;;) {
                const auto size = ::read(fd, report, sizeof(report));
                if (size < 0 && errno == EINTR) continue;
                if (size < 0 && errno == EAGAIN) return;
                if (size <= 0) {
                    watch->setEnabled(false);
                    watch->deleteLater();
                    m_headsetConnected = false;
                    m_headsetMuted = false;
                    Q_EMIT headsetMutedChanged();
                    return;
                }
                if (size != 2 || report[0] != 0x08 || report[1] != 0x00) continue;
                refresh(true);
                retry->start(100); // Some presses arrive before the latch updates.
            }
        });
        return;
    }
}

void PanelSession::microphoneEvent(bool deviceChanged)
{
    if (!m_live) return;
    if (deviceChanged) {
        const int generation = ++m_micGeneration;
        runDeviceCommand(m_wpctl, {"inspect", source}, [this, generation](bool, const QString &info) {
            if (generation != m_micGeneration) return;
            static const QRegularExpression card(R"rx(\balsa\.card\s*=\s*"(\d+)")rx");
            const auto next = card.match(info).captured(1);
            if (next != m_micCard) m_micKnown = false;
            m_micCard = next;
            microphoneEvent();
        });
    } else if (!m_micDelay.isActive()) {
        m_micDelay.start();
    }
}

void PanelSession::refreshMicrophone()
{
    if (m_micReading) { m_micAgain = true; return; }
    m_micReading = true;
    const int generation = m_micGeneration;
    runDeviceCommand(m_wpctl, {"get-volume", source}, [this, generation](bool success, const QString &output) {
        const auto match = volumePattern.match(output);
        const bool ready = success && match.hasMatch();
        const bool muted = ready && !match.captured(2).isEmpty();
        auto finish = [this, generation, ready, muted](bool ok, const QString &control) {
            m_micReading = false;
            if (generation == m_micGeneration) {
                const bool silent = muted || (ok && control.contains("values=off") && !control.contains(",on"));
                const bool notify = ready && m_micKnown && silent != m_micMuted;
                m_micKnown = ready;
                m_micMuted = silent;
                updateDevices({{"micReady", ready}, {"micMuted", muted}});
                if (notify) Q_EMIT microphoneFeedback(silent);
            }
            if (m_micAgain) { m_micAgain = false; microphoneEvent(); }
        };
        if (!ready || muted || m_micCard.isEmpty()) finish(false, {});
        else runDeviceCommand(QStandardPaths::findExecutable("amixer"),
            {"-c", m_micCard, "cget", "name=Mic Capture Switch"}, finish);
    });
}

void PanelSession::refreshVolume()
{
    m_volumeAgain = m_audio.state() != QProcess::NotRunning;
    if (!m_volumeAgain) startAudio(getVolume);
}

void PanelSession::startAudio(const QStringList &arguments, bool updating)
{
    if (m_wpctl.isEmpty()) {
        return;
    }
    if (m_audio.state() != QProcess::NotRunning) {
        if (updating) {
            if (!m_pendingAudio.isEmpty() && arguments.first() == QStringLiteral("set-volume")
                && m_pendingAudio.back().first() == arguments.first()) {
                m_pendingAudio.back() = arguments;
            } else {
                m_pendingAudio.enqueue(arguments);
            }
        }
        return;
    }
    m_audioUpdate = updating;
    m_audio.start(m_wpctl, arguments);
}

void PanelSession::setVolume(int volume)
{
    startAudio({QStringLiteral("set-volume"), sink, QString::number(qBound(0, volume, 100)) + u'%'}, true);
}

void PanelSession::toggleMute()
{
    startAudio({QStringLiteral("set-mute"), sink, QStringLiteral("toggle")}, true);
}

void PanelSession::updateDevices(const QVariantMap &changes)
{
    bool changed = false;
    for (auto item = changes.cbegin(); item != changes.cend(); ++item) {
        if (m_devices.value(item.key()) != item.value()) {
            m_devices.insert(item.key(), item.value());
            changed = true;
        }
    }
    if (changed) {
        Q_EMIT devicesChanged();
    }
}

void PanelSession::runDeviceCommand(const QString &program, const QStringList &arguments, ProcessResult finished)
{
    if (program.isEmpty()) {
        finished(false, {});
        return;
    }
    auto *process = new QProcess(this);
    auto environment = QProcessEnvironment::systemEnvironment();
    environment.insert(QStringLiteral("LC_ALL"), QStringLiteral("C"));
    process->setProcessEnvironment(environment);
    connect(process, &QProcess::finished, this, [process, finished](int code, QProcess::ExitStatus status) {
        const auto output = QString::fromUtf8(process->readAllStandardOutput()).trimmed();
        process->deleteLater();
        finished(code == 0 && status == QProcess::NormalExit, output);
    });
    connect(process, &QProcess::errorOccurred, this, [process, finished](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            process->deleteLater();
            finished(false, {});
        }
    });
    QTimer::singleShot(2500, process, [process] {
        if (process->state() != QProcess::NotRunning) {
            process->kill();
        }
    });
    process->start(program, arguments);
}

void PanelSession::probeDevice(const QString &device, const QString &program, const QStringList &arguments,
                               ProcessResult finished)
{
    if (m_deviceProbes.contains(device) || m_deviceChanges.contains(device)) {
        return;
    }
    m_deviceProbes.insert(device);
    runDeviceCommand(program, arguments, [this, device, finished](bool success, const QString &output) {
        m_deviceProbes.remove(device);
        if (!m_deviceChanges.contains(device)) {
            finished(success, output);
        }
    });
}

void PanelSession::changeDevice(const QString &device, const QString &program, const QStringList &arguments)
{
    if (!m_live || m_deviceChanges.contains(device)) {
        return;
    }
    m_deviceChanges.insert(device);
    runDeviceCommand(program, arguments, [this, device](bool success, const QString &) {
        m_deviceChanges.remove(device);
        if (!success) {
            Q_EMIT actionFailed(tr("Aygıt ayarı değiştirilemedi."));
        }
        refreshDevices();
    });
}

void PanelSession::refreshDevices()
{
    if (!m_live) {
        return;
    }
    probeDevice(QStringLiteral("wifi"), m_nmcli,
                {QStringLiteral("-t"), QStringLiteral("-f"), QStringLiteral("WIFI-HW,WIFI"),
                 QStringLiteral("general"), QStringLiteral("status")},
                [this](bool success, const QString &output) {
        const auto fields = output.split(u':');
        const bool ready = success && fields.size() == 2 && fields[0] == u"enabled"
            && (fields[1] == u"enabled" || fields[1] == u"disabled");
        updateDevices({{QStringLiteral("wifiReady"), ready},
                       {QStringLiteral("wifiOn"), ready && fields[1] == u"enabled"}});
    });
    probeDevice(QStringLiteral("bluetooth"), m_bluetoothctl,
                {QStringLiteral("--timeout"), QStringLiteral("2"), QStringLiteral("show")},
                [this](bool success, const QString &output) {
        static const auto powered = QRegularExpression(QStringLiteral(R"((?:^|\n)\s*Powered:\s*(yes|no)\b)"));
        const auto match = powered.match(output);
        updateDevices({{QStringLiteral("bluetoothReady"), success && match.hasMatch()},
                       {QStringLiteral("bluetoothOn"), success && match.captured(1) == u"yes"}});
    });
    microphoneEvent();
    probeDevice(QStringLiteral("power"), m_powerprofilesctl, {QStringLiteral("list")},
                [this](bool success, const QString &output) {
        static const auto pattern = QRegularExpression(
            QStringLiteral(R"(^\s*(\*)?\s*(power-saver|balanced|performance):\s*$)"),
            QRegularExpression::MultilineOption);
        QStringList available;
        QString current;
        if (success) {
            auto matches = pattern.globalMatch(output);
            while (matches.hasNext()) {
                const auto match = matches.next();
                available.append(match.captured(2));
                if (match.hasCaptured(1)) {
                    current = match.captured(2);
                }
            }
        }
        updateDevices({{QStringLiteral("powerProfile"), current}, {QStringLiteral("powerProfiles"), available}});
    });
    refreshBrightness();
}

void PanelSession::refreshBrightness()
{
    if (!m_live || !m_writingBrightness.isEmpty())
        return;
    const auto revision = ++m_brightnessRevision;
    const auto fallback = [this, revision] {
        runDeviceCommand(m_brightnessctl, {"--class=backlight", "--machine-readable", "info"},
                         [this, revision](bool success, const QString &output) {
            if (revision != m_brightnessRevision) return;
            const auto fields = output.section(u'\n', 0, 0).split(u',');
            bool parsed = false;
            const int percent = fields.value(3).chopped(1).toInt(&parsed);
            QVariantList rows;
            if (success && parsed && percent >= 0 && percent <= 100)
                rows.append(QVariantMap{{"id", "backlight"}, {"label", fields.first()}, {"value", percent}, {"maximum", 100}});
            publishBrightness(rows);
        });
    };
    const auto bus = QDBusConnection::sessionBus();
    auto message = QDBusMessage::createMethodCall(brightnessService, brightnessRoot, propertiesInterface, "Get");
    message << brightnessService << QStringLiteral("DisplaysDBusNames");
    auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(message, 1200), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, bus, revision, fallback](QDBusPendingCallWatcher *call) {
        const QDBusPendingReply<QDBusVariant> reply = *call;
        call->deleteLater();
        if (revision != m_brightnessRevision) return;
        const auto names = reply.isError() ? QStringList() : reply.value().variant().toStringList();
        if (names.isEmpty()) return fallback();

        // Probe in parallel, but publish once in PowerDevil's order. A late reply
        // must never roll back a new gesture or a hotplug.
        struct Batch { int remaining; QVariantList rows; };
        auto batch = std::make_shared<Batch>(Batch{int(names.size()), QVariantList(names.size())});
        for (int index = 0; index < names.size(); ++index) {
            const auto id = names[index];
            auto read = QDBusMessage::createMethodCall(brightnessService, brightnessRoot + u'/' + id, propertiesInterface, "GetAll");
            read << brightnessInterface;
            auto *probe = new QDBusPendingCallWatcher(bus.asyncCall(read, 1200), this);
            connect(probe, &QDBusPendingCallWatcher::finished, this, [this, revision, fallback, batch, id, index](QDBusPendingCallWatcher *call) {
                const QDBusPendingReply<QVariantMap> data = *call;
                call->deleteLater();
                if (revision != m_brightnessRevision) return;
                const auto properties = data.isError() ? QVariantMap() : data.value();
                const int maximum = properties.value("MaxBrightness").toInt();
                if (maximum > 0 && properties.contains("Brightness")) {
                    const auto value = qBound(0, qRound(properties.value("Brightness").toDouble() * 100 / maximum), 100);
                    batch->rows[index] = QVariantMap{{"id", id}, {"label", properties.value("Label")}, {"value", value}, {"maximum", maximum}};
                }
                if (--batch->remaining) return;
                batch->rows.removeAll(QVariant());
                if (batch->rows.isEmpty()) return fallback();
                publishBrightness(batch->rows);
            });
        }
    });
}

void PanelSession::publishBrightness(const QVariantList &displays)
{
    const auto first = displays.value(0).toMap();
    updateDevices({{"brightness", first.value("value", -1)}, {"brightnessLabel", first.value("label")},
                   {"brightnessDisplays", displays}});
}

void PanelSession::setBrightness(int percent, const QString &display)
{
    if (!m_live) return;
    percent = qBound(1, percent, 100);
    auto displays = m_devices.value("brightnessDisplays").toList();
    for (auto &entry : displays) {
        auto row = entry.toMap();
        const auto id = row.value("id").toString();
        if (!display.isEmpty() && id != display) continue;
        ++m_brightnessRevision;
        row["value"] = percent;
        entry = row;
        if (m_writingBrightness.contains(id))
            m_pendingBrightness.insert(id, percent);
        else
            sendBrightness(id, percent, row.value("maximum").toInt());
    }
    publishBrightness(displays);
}

void PanelSession::sendBrightness(const QString &id, int percent, int maximum)
{
    m_writingBrightness.insert(id);
    const auto done = [this, id, maximum](bool success) {
        m_writingBrightness.remove(id);
        if (m_pendingBrightness.contains(id)) {
            sendBrightness(id, m_pendingBrightness.take(id), maximum);
            return;
        }
        if (!success) Q_EMIT actionFailed(tr("Ekran parlaklığı değiştirilemedi."));
        if (m_writingBrightness.isEmpty()) {
            // One read-back after the whole drag, including slow external displays.
            QTimer::singleShot(350, this, [this, revision = m_brightnessRevision] {
                if (revision == m_brightnessRevision) refreshBrightness();
            });
        }
    };
    if (id == u"backlight") {
        runDeviceCommand(m_brightnessctl, {"--class=backlight", "set", QString::number(percent) + u'%'},
                         [done](bool success, const QString &) { done(success); });
        return;
    }
    auto message = QDBusMessage::createMethodCall(brightnessService, brightnessRoot + u'/' + id, brightnessInterface, "SetBrightness");
    message << qMax(1, qRound(percent * maximum / 100.0)) << uint(1);
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message, 1200), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [done](QDBusPendingCallWatcher *call) {
        const QDBusPendingReply<> reply = *call;
        call->deleteLater();
        done(!reply.isError());
    });
}

void PanelSession::setPowerProfile(const QString &profile)
{
    if (m_devices.value(QStringLiteral("powerProfiles")).toStringList().contains(profile)) {
        changeDevice(QStringLiteral("power"), m_powerprofilesctl, {QStringLiteral("set"), profile});
    }
}

void PanelSession::toggleDevice(const QString &device)
{
    if (device == u"wifi" && m_devices.value(QStringLiteral("wifiReady")).toBool()) {
        changeDevice(device, m_nmcli, {QStringLiteral("radio"), QStringLiteral("wifi"),
                     m_devices.value(QStringLiteral("wifiOn")).toBool() ? QStringLiteral("off") : QStringLiteral("on")});
    } else if (device == u"bluetooth" && m_devices.value(QStringLiteral("bluetoothReady")).toBool()) {
        changeDevice(device, m_bluetoothctl, {QStringLiteral("--timeout"), QStringLiteral("2"), QStringLiteral("power"),
                     m_devices.value(QStringLiteral("bluetoothOn")).toBool() ? QStringLiteral("off") : QStringLiteral("on")});
    } else if (device == u"microphone" && m_devices.value(QStringLiteral("micReady")).toBool()) {
        changeDevice(device, m_wpctl, {QStringLiteral("set-mute"), source, QStringLiteral("toggle")});
    }
}

void PanelSession::openPhone()
{
    if (m_live && (m_kdeConnect.isEmpty() || !QProcess::startDetached(m_kdeConnect, {}))) {
        Q_EMIT actionFailed(tr("KDE Connect açılamadı."));
    }
}

void PanelSession::refreshMedia()
{
    const auto bus = QDBusConnection::sessionBus();
    if (m_mediaRefreshing)
        return;
    if (!bus.isConnected()) {
        m_mediaPlayers.clear();
        m_playerApps.clear();
        publishMedia();
        return;
    }
    m_mediaRefreshing = true;
    const auto message = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.DBus"),
        QStringLiteral("/org/freedesktop/DBus"), QStringLiteral("org.freedesktop.DBus"),
        QStringLiteral("ListNames"));
    auto *listWatcher = new QDBusPendingCallWatcher(bus.asyncCall(message, 1200), this);
    connect(listWatcher, &QDBusPendingCallWatcher::finished, this, [this, bus](QDBusPendingCallWatcher *call) {
        const QDBusPendingReply<QStringList> list = *call;
        call->deleteLater();
        static const auto prefix = QStringLiteral("org.mpris.MediaPlayer2.");
        QStringList services;
        if (!list.isError()) {
            for (const auto &name : list.value()) {
                if (name.startsWith(prefix)) {
                    services.append(name);
                }
            }
        }
        std::sort(services.begin(), services.end());
        services = services.mid(0, 64);
        if (services.isEmpty()) {
            m_mediaRefreshing = false;
            m_mediaPlayers.clear();
            m_playerApps.clear();
            publishMedia();
            return;
        }

        struct MediaRefresh {
            QMap<QString, QVariantMap> players;
            qsizetype pending = 0;
        };
        const auto batch = std::make_shared<MediaRefresh>();
        batch->pending = services.size();
        const auto finish = [this, batch] {
            if (--batch->pending > 0)
                return;
            m_mediaRefreshing = false;
            m_mediaPlayers = batch->players;
            // Old process identities cannot donate a label to a restarted service.
            m_playerApps.removeIf([this](auto it) { return !m_mediaPlayers.contains(it.key()); });
            publishMedia();
        };
        for (const auto &service : services) {
            // Resolve first, then query metadata and route controls to that
            // unique owner. A restart under the same service name cannot
            // receive a delayed command meant for the previous session.
            auto ownerMessage = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.DBus"),
                QStringLiteral("/org/freedesktop/DBus"), QStringLiteral("org.freedesktop.DBus"), QStringLiteral("GetNameOwner"));
            ownerMessage << service;
            auto *ownerCall = new QDBusPendingCallWatcher(bus.asyncCall(ownerMessage, 1200), this);
            connect(ownerCall, &QDBusPendingCallWatcher::finished, this, [this, bus, batch, service, finish](QDBusPendingCallWatcher *call) {
                const QDBusPendingReply<QString> ownerReply = *call;
                call->deleteLater();
                const auto owner = ownerReply.isError() ? QString() : ownerReply.value();
                const auto id = mediaSessionId(service, owner);
                if (id.isEmpty()) {
                    finish();
                    return;
                }
                if (!m_playerApps.contains(id)) {
                    m_playerApps.insert(id, {});
                    auto identity = QDBusMessage::createMethodCall(owner, playerPath, propertiesInterface, QStringLiteral("Get"));
                    identity.setAutoStartService(false);
                    identity << QStringLiteral("org.mpris.MediaPlayer2") << QStringLiteral("DesktopEntry");
                    auto *named = new QDBusPendingCallWatcher(bus.asyncCall(identity, 1200), this);
                    connect(named, &QDBusPendingCallWatcher::finished, this, [this, id](QDBusPendingCallWatcher *answer) {
                        const QDBusPendingReply<QDBusVariant> entry = *answer;
                        answer->deleteLater();
                        if (!entry.isError() && m_playerApps.contains(id))
                            m_playerApps.insert(id, mediaLine(entry.value().variant().toString()));
                    });
                }
                auto message = QDBusMessage::createMethodCall(owner, playerPath, propertiesInterface, QStringLiteral("GetAll"));
                message.setAutoStartService(false);
                message << playerInterface;
                auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(message, 1200), this);
                connect(watcher, &QDBusPendingCallWatcher::finished, this,
                    [this, batch, service, id, finish](QDBusPendingCallWatcher *playerCall) {
                    const QDBusPendingReply<QVariantMap> reply = *playerCall;
                    playerCall->deleteLater();
                    if (!reply.isError()) {
                        const auto properties = reply.value();
                        const auto metadata = qdbus_cast<QVariantMap>(properties.value(QStringLiteral("Metadata")));
                        const auto art = QUrl(metadata.value(QStringLiteral("mpris:artUrl")).toString());
                        bool positionOk = false, durationOk = false;
                        const auto position = properties.value(QStringLiteral("Position")).toLongLong(&positionOk);
                        const auto duration = metadata.value(QStringLiteral("mpris:length")).toLongLong(&durationOk);
                        const bool positionKnown = positionOk && position >= 0;
                        const bool canControl = !properties.contains("CanControl") || properties.value("CanControl").toBool();
                        auto address = metadata.value(QStringLiteral("xesam:url")).toString();
                        if (address.isEmpty())
                            address = metadata.value(QStringLiteral("kde:mediaSrc")).toString();
                        auto brand = mediaBrand(address, metadata.value(QStringLiteral("xesam:title")).toString());
                        if (brand.isEmpty() && address.isEmpty())
                            brand = mediaBrand(art.toString(), {});
                        QVariantMap state{
                            {QStringLiteral("available"), true},
                            {QStringLiteral("player"), service.mid(QStringLiteral("org.mpris.MediaPlayer2.").size())},
                            {"address", address.left(300)}, {"brand", brand}, {"app", m_playerApps.value(id)},
                            {QStringLiteral("title"), mediaLine(metadata.value(QStringLiteral("xesam:title")).toString())},
                            {QStringLiteral("artist"), mediaLine(metadata.value(QStringLiteral("xesam:artist")).toStringList().join(QStringLiteral(", ")))},
                            {QStringLiteral("album"), mediaLine(metadata.value(QStringLiteral("xesam:album")).toString())},
                            {QStringLiteral("artwork"), art.isLocalFile() && QFileInfo(art.toLocalFile()).isFile() ? art : QUrl()},
                            {"cover", (art.isLocalFile() && QFileInfo(art.toLocalFile()).isFile()) || art.scheme() == u"https" ? art : mediaPicture(address)},
                            {QStringLiteral("duration"), durationOk && duration > 0 ? duration / 1000 : 0},
                            {"canSeek", canControl && properties.value("CanSeek").toBool()},
                            {"trackPath", mediaTrackPath(metadata.value("mpris:trackid"))},
                            {QStringLiteral("position"), positionKnown ? position / 1000 : -1},
                            {QStringLiteral("sampledAt"), positionKnown ? QDateTime::currentMSecsSinceEpoch() : 0},
                            {QStringLiteral("rate"), properties.value(QStringLiteral("Rate"), 1.0)},
                            {QStringLiteral("playing"), properties.value(QStringLiteral("PlaybackStatus")).toString() == u"Playing"},
                            {QStringLiteral("playable"), canControl && properties.value(QStringLiteral("CanPlay")).toBool()},
                            {QStringLiteral("pausable"), canControl && properties.value(QStringLiteral("CanPause")).toBool()},
                            {QStringLiteral("previous"), canControl && properties.value(QStringLiteral("CanGoPrevious")).toBool()},
                            {QStringLiteral("next"), canControl && properties.value(QStringLiteral("CanGoNext")).toBool()},
                        };
                        // Keep bounded exact matching metadata only in this refresh batch;
                        // published media omits these internal fields.
                        const auto exactTitle = metadata.value(QStringLiteral("xesam:title")).toString();
                        state.insert("coverTitle", exactTitle.size() <= 1000 ? exactTitle : QString());
                        state.insert("coverLengthUs", durationOk && duration > 0 ? duration : 0);
                        bool browserPidOk = false;
                        const auto browserPid = metadata.value(QStringLiteral("kde:pid")).toLongLong(&browserPidOk);
                        state.insert("coverBrowserPid", browserPidOk && browserPid > 0 ? browserPid : 0);
                        state.insert("sourceId", id);
                        // Seek is only advertised when both timeline and exact track are known.
                        state.insert("canSeek", mediaSeekTarget(state, 0).has_value());
                        batch->players.insert(id, state);
                    }
                    finish();
                });
            });
        }
    });
}

void PanelSession::publishMedia(bool selectionChanged)
{
    const auto rows = mediaSourceRows(m_mediaPlayers);
    const bool sourcesChanged = rows != m_mediaSources;
    m_mediaSources = rows;
    m_player = chooseMediaSession(m_mediaPlayers, m_selectedMediaSource, m_player);
    const auto state = mediaWithLocalCover(m_mediaPlayers, m_player);
    if (m_media != state) {
        m_media = state;
        Q_EMIT mediaChanged();
    }
    if (selectionChanged || sourcesChanged)
        Q_EMIT mediaSourcesChanged();
}

bool PanelSession::selectMediaSource(const QString &id)
{
    if (!m_live || (!id.isEmpty() && !m_mediaPlayers.contains(id)))
        return false;
    if (m_selectedMediaSource == id)
        return true;
    m_selectedMediaSource = id;
    publishMedia(true);
    return true;
}

void PanelSession::playerChanged()
{
    QTimer::singleShot(60, this, &PanelSession::refreshMedia);
}

void PanelSession::seekMedia(qint64 milliseconds)
{
    seekMediaFor(m_player, m_media.value("trackPath").toString(), milliseconds);
}

void PanelSession::seekMediaFor(const QString &expectedId, const QString &expectedTrack, qint64 milliseconds)
{
    if (expectedId != m_player || expectedTrack != m_media.value("trackPath").toString())
        return;
    const auto owner = mediaSessionOwner(expectedId);
    const auto target = mediaSeekTarget(m_media, milliseconds);
    if (owner.isEmpty() || !target)
        return;
    auto message = QDBusMessage::createMethodCall(owner, playerPath, playerInterface, QStringLiteral("SetPosition"));
    message.setAutoStartService(false);
    message << QVariant::fromValue(QDBusObjectPath(expectedTrack)) << *target * 1000;
    // The player's next reported sample is the only source of displayed position.
    auto *watch = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message, 1200), this);
    connect(watch, &QDBusPendingCallWatcher::finished, this, [this, watch] {
        if (watch->isError()) Q_EMIT actionFailed(tr("Oynatma konumu değiştirilemedi."));
        watch->deleteLater();
        QTimer::singleShot(350, this, &PanelSession::refreshMedia);
    });
}

void PanelSession::mediaCommand(const QString &command)
{
    mediaCommandFor(m_player, command);
}

void PanelSession::mediaCommandFor(const QString &expectedId, const QString &command)
{
    const auto owner = mediaSessionOwner(expectedId);
    if (owner.isEmpty() || expectedId != m_player || !mediaCommandAllowed(m_media, command))
        return;
    auto message = QDBusMessage::createMethodCall(owner, playerPath, playerInterface, command);
    message.setAutoStartService(false);
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message, 1200), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *call) {
        const QDBusPendingReply<> reply = *call;
        call->deleteLater();
        if (reply.isError())
            Q_EMIT actionFailed(tr("Medya oynatıcısı yanıt vermedi."));
        refreshMedia();
    });
}

void PanelSession::notifyTimer()
{
    if (!m_live) {
        return;
    }
    auto message = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.Notifications"),
        QStringLiteral("/org/freedesktop/Notifications"), QStringLiteral("org.freedesktop.Notifications"),
        QStringLiteral("Notify"));
    message << QStringLiteral("Prizma") << uint(0) << QStringLiteral("chronometer")
            << tr("Odak süresi doldu") << QString() << QStringList() << QVariantMap() << 5000;
    QDBusConnection::sessionBus().asyncCall(message, 1200);
}

void PanelSession::notifyReminder(const QString &text)
{
    if (!m_live)
        return;
    auto message = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.Notifications"),
        QStringLiteral("/org/freedesktop/Notifications"), QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("Notify"));
    // Stays until it is dismissed: the island shows a reminder for less than a minute.
    message << QStringLiteral("Prizma") << uint(0) << QStringLiteral("alarm-symbolic") << tr("Hatırlatma")
            << text.toHtmlEscaped() << QStringList() << QVariantMap{{"sound-name", "alarm-clock-elapsed"}} << 0;
    QDBusConnection::sessionBus().asyncCall(message, 1200);
}

void PanelSession::setMemoryAppsBlocked(bool blocked)
{
    if (m_memoryBlocked == blocked)
        return;
    m_memoryBlocked = blocked;
    ++m_memoryGeneration;
    if (blocked && !m_memoryApps.isEmpty()) {
        m_memoryApps.clear();
        Q_EMIT memoryAppsChanged();
    }
}

void PanelSession::refreshMemoryApps()
{
    if (!m_live || m_memoryBlocked || m_memoryScanning)
        return;
    m_memoryScanning = true;
    auto *watcher = new QFutureWatcher<QVariantList>(this);
    connect(watcher, &QFutureWatcher<QVariantList>::finished, this, [this, watcher, generation = m_memoryGeneration] {
        m_memoryScanning = false;
        watcher->deleteLater();
        // A worker started before privacy was entered must not publish even
        // if the private session has already ended. Never start a second
        // worker while the old read is still finishing.
        if (m_memoryBlocked || generation != m_memoryGeneration)
            return;
        const auto rows = watcher->result();
        if (m_memoryApps != rows) {
            m_memoryApps = rows;
            Q_EMIT memoryAppsChanged();
        }
    });
    watcher->setFuture(QtConcurrent::run([] { return SystemReadings().applicationMemory(); }));
}
