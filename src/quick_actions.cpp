#include "quick_actions.h"

#include <KConfigGroup>
#include <KSharedConfig>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QMap>
#include <QProcess>
#include <QRegularExpression>
#include <QSettings>
#include <QTimer>

#include <algorithm>

namespace {
const QString screenSaver = QStringLiteral("org.freedesktop.ScreenSaver");
const QString modeBefore = QStringLiteral("panel/nightLightModeBefore");
}

QuickActions::QuickActions(bool live, QObject *parent) : QObject(parent), m_live(live)
{
    if (live) {
        QDBusConnection::sessionBus().connect("org.kde.KWin", "/org/kde/KWin/NightLight",
            "org.freedesktop.DBus.Properties", "PropertiesChanged", this, SLOT(readNightLight()));
        readNightLight();
    }
}

void QuickActions::run(const QString &program, const QStringList &arguments, int timeout, std::function<void(bool, const QString &)> done)
{
    auto *process = new QProcess(this);
    auto environment = QProcessEnvironment::systemEnvironment();
    environment.insert(QStringLiteral("LC_ALL"), QStringLiteral("C.UTF-8"));
    process->setProcessEnvironment(environment);
    connect(process, &QProcess::finished, this, [process, done](int code, QProcess::ExitStatus status) {
        process->deleteLater();
        done(status == QProcess::NormalExit && code == 0, QString::fromUtf8(process->readAllStandardOutput()));
    });
    connect(process, &QProcess::errorOccurred, this, [process, done](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        process->deleteLater();
        done(false, {});
    });
    process->start(program, arguments);
    process->closeWriteChannel();
    QTimer::singleShot(timeout, process, [process] { process->kill(); });
}

QStringList QuickActions::splitTerse(const QString &line)
{
    QStringList fields{QString()};
    for (qsizetype i = 0; i < line.size(); ++i) {
        if (line.at(i) == u'\\' && i + 1 < line.size())
            fields.last() += line.at(++i);
        else if (line.at(i) == u':')
            fields.append(QString());
        else
            fields.last() += line.at(i);
    }
    return fields;
}

QVariantList QuickActions::parseNetworks(const QString &output, const QStringList &known)
{
    QMap<QString, QVariantMap> found;
    for (const auto &line : output.split(u'\n', Qt::SkipEmptyParts)) {
        const auto fields = splitTerse(line);
        if (fields.size() < 4 || fields.at(3).isEmpty())
            continue;
        const auto name = fields.at(3).left(64);
        const bool active = fields.at(0) == u"*";
        const int strength = qBound(0, fields.at(1).toInt(), 100);
        const auto before = found.value(name);
        // One name can come from several stations; the one in use or else the strongest stands for it.
        if (before.value("active").toBool() || (!active && before.value("signal", -1).toInt() >= strength))
            continue;
        const auto security = fields.at(2);
        found.insert(name, {{"name", name}, {"signal", strength}, {"secure", !security.isEmpty() && security != u"--"}, {"active", active}, {"known", known.contains(name)}});
    }
    auto rows = found.values();
    std::stable_sort(rows.begin(), rows.end(), [](const QVariantMap &a, const QVariantMap &b) {
        for (const auto *key : {"active", "known"}) {
            if (a.value(QLatin1String(key)) != b.value(QLatin1String(key)))
                return a.value(QLatin1String(key)).toBool();
        }
        return a.value("signal").toInt() > b.value("signal").toInt();
    });
    QVariantList networks;
    for (const auto &row : rows.mid(0, 24))
        networks.append(row);
    return networks;
}

QVariantList QuickActions::parseDevices(const QString &all, const QString &connected)
{
    static const QRegularExpression line(QStringLiteral("^Device ((?:[0-9A-F]{2}:){5}[0-9A-F]{2}) (.+)$"), QRegularExpression::MultilineOption);
    QStringList joined;
    for (auto match = line.globalMatch(connected); match.hasNext();)
        joined.append(match.next().captured(1));
    QVariantList devices;
    for (auto match = line.globalMatch(all); match.hasNext();) {
        const auto device = match.next();
        const QVariantMap row{{"address", device.captured(1)}, {"name", device.captured(2).trimmed().left(80)}, {"connected", joined.contains(device.captured(1))}};
        if (row.value("connected").toBool())
            devices.prepend(row);
        else
            devices.append(row);
    }
    return devices;
}

void QuickActions::setWorking(const QString &name)
{
    if (m_working == name)
        return;
    m_working = name;
    Q_EMIT workingChanged();
}

void QuickActions::refresh()
{
    readNightLight();
}

void QuickActions::refreshNetworks()
{
    if (!m_live)
        return;
    run(QStringLiteral("nmcli"), {"-t", "-f", "NAME,TYPE", "connection", "show"}, 5000, [this](bool, const QString &saved) {
        QStringList known;
        for (const auto &line : saved.split(u'\n', Qt::SkipEmptyParts)) {
            const auto fields = splitTerse(line);
            if (fields.size() == 2 && fields.at(1).contains(u"wireless"))
                known.append(fields.first());
        }
        run(QStringLiteral("nmcli"), {"-t", "-f", "IN-USE,SIGNAL,SECURITY,SSID", "device", "wifi", "list", "--rescan", "auto"}, 15000, [this, known](bool worked, const QString &list) {
            const auto networks = parseNetworks(list, known);
            if (!worked || networks == m_networks)
                return;
            m_networks = networks;
            Q_EMIT networksChanged();
        });
    });
}

void QuickActions::refreshBluetooth()
{
    if (!m_live)
        return;
    run(QStringLiteral("bluetoothctl"), {"devices", "Paired"}, 4000, [this](bool worked, const QString &all) {
        if (!worked)
            return;
        run(QStringLiteral("bluetoothctl"), {"devices", "Connected"}, 4000, [this, all](bool, const QString &connected) {
            const auto devices = parseDevices(all, connected);
            if (devices == m_bluetooth)
                return;
            m_bluetooth = devices;
            Q_EMIT bluetoothChanged();
        });
    });
}

void QuickActions::join(const QString &network)
{
    const auto row = std::find_if(m_networks.cbegin(), m_networks.cend(), [&network](const QVariant &entry) { return entry.toMap().value("name") == network; });
    if (!m_live || !m_working.isEmpty() || row == m_networks.cend() || row->toMap().value("active").toBool())
        return;
    const bool known = row->toMap().value("known").toBool();
    if (!known && row->toMap().value("secure").toBool()) {
        Q_EMIT passwordNeeded();
        return;
    }
    setWorking(network);
    const auto arguments = known ? QStringList{"connection", "up", "id", network} : QStringList{"device", "wifi", "connect", network};
    run(QStringLiteral("nmcli"), arguments, 30000, [this, network](bool worked, const QString &) {
        setWorking({});
        Q_EMIT finished(network, worked);
        refreshNetworks();
    });
}

void QuickActions::toggleBluetooth(const QString &address)
{
    const auto row = std::find_if(m_bluetooth.cbegin(), m_bluetooth.cend(), [&address](const QVariant &entry) { return entry.toMap().value("address") == address; });
    if (!m_live || !m_working.isEmpty() || row == m_bluetooth.cend())
        return;
    const auto device = row->toMap();
    setWorking(address);
    run(QStringLiteral("bluetoothctl"), {device.value("connected").toBool() ? "disconnect" : "connect", address}, 20000, [this, device](bool worked, const QString &) {
        setWorking({});
        Q_EMIT finished(device.value("name").toString(), worked);
        refreshBluetooth();
    });
}

void QuickActions::setAwake(bool awake)
{
    if (!m_live || awake == m_awake)
        return;
    m_awake = awake;
    Q_EMIT awakeChanged();
    // The desktop drops the request by itself when this program ends.
    auto message = QDBusMessage::createMethodCall(screenSaver, QStringLiteral("/ScreenSaver"), screenSaver, awake ? QStringLiteral("Inhibit") : QStringLiteral("UnInhibit"));
    if (!awake) {
        if (m_cookie)
            QDBusConnection::sessionBus().asyncCall(message << m_cookie, 3000);
        m_cookie = 0;
        return;
    }
    message << QStringLiteral("Prizma") << QStringLiteral("Uyanık tut");
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message, 3000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *call) {
        const QDBusPendingReply<uint> reply = *call;
        call->deleteLater();
        if (reply.isError()) {
            m_awake = false;
            Q_EMIT awakeChanged();
        } else if (m_awake) {
            m_cookie = reply.value();
        } else {
            QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(screenSaver, QStringLiteral("/ScreenSaver"), screenSaver, QStringLiteral("UnInhibit")) << reply.value(), 3000);
        }
    });
}

void QuickActions::readNightLight()
{
    if (!m_live)
        return;
    auto message = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/org/kde/KWin/NightLight"),
        QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"));
    const auto revision = ++m_nightRevision;
    message << QStringLiteral("org.kde.KWin.NightLight");
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message, 2000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, revision](QDBusPendingCallWatcher *call) {
        const QDBusPendingReply<QVariantMap> reply = *call;
        call->deleteLater();
        if (revision != m_nightRevision) return;
        const auto props = reply.isError() ? QVariantMap() : reply.value();
        const bool available = props.value("available").toBool() && !props.value("inhibited").toBool();
        const bool on = available && props.value("enabled").toBool();
        if (available == m_nightAvailable && on == m_nightLight)
            return;
        m_nightAvailable = available;
        m_nightLight = on;
        Q_EMIT nightLightChanged();
    });
}

void QuickActions::toggleNightLight()
{
    if (!m_live || !m_nightAvailable)
        return;
    const auto config = KSharedConfig::openConfig(QStringLiteral("kwinrc"), KConfig::NoGlobals);
    config->reparseConfiguration();
    auto group = config->group(QStringLiteral("NightColor"));
    QSettings settings;
    if (!m_nightLight) {
        // Warm at once, whatever the hour. The usual timetable returns when it is switched off here.
        settings.setValue(modeBefore, group.readEntry("Mode"));
        group.writeEntry("Mode", "Constant", KConfig::Notify);
        group.writeEntry("Active", true, KConfig::Notify);
    } else {
        group.writeEntry("Active", false, KConfig::Notify);
        if (settings.contains(modeBefore)) {
            const auto mode = settings.value(modeBefore).toString();
            if (mode.isEmpty())
                group.deleteEntry("Mode", KConfig::Notify);
            else
                group.writeEntry("Mode", mode, KConfig::Notify);
            settings.remove(modeBefore);
        }
    }
    if (!config->syncNow()) { readNightLight(); return; }
    ++m_nightRevision;
    m_nightLight = !m_nightLight;
    Q_EMIT nightLightChanged();
    QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/KWin"),
        QStringLiteral("org.kde.KWin"), QStringLiteral("reconfigure")), 2000);
    QTimer::singleShot(1500, this, &QuickActions::readNightLight);
}
