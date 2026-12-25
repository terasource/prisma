#include "battery_info.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>

namespace {
const QString service = QStringLiteral("org.freedesktop.UPower");

QDBusMessage call(const QString &path, const QString &interface, const QString &method, const QVariantList &arguments = {})
{
    auto message = QDBusMessage::createMethodCall(service, path, interface, method);
    message.setArguments(arguments);
    return message;
}
}

BatteryInfo::BatteryInfo(bool live, QObject *parent) : QObject(parent), m_live(live)
{
    m_timer.setInterval(3000);
    connect(&m_timer, &QTimer::timeout, this, &BatteryInfo::refresh);
}

void BatteryInfo::setWatching(bool watching)
{
    if (watching == m_timer.isActive())
        return;
    if (watching) {
        m_timer.start();
        refresh();
    } else {
        m_timer.stop();
    }
    Q_EMIT watchingChanged();
}

QVariantMap BatteryInfo::describe(const QVariantMap &properties)
{
    // UPower: 1 charging, 2 discharging, 3 empty, 4 full, 5 and 6 waiting.
    const int state = properties.value("State").toInt();
    const double design = properties.value("EnergyFullDesign").toDouble(), full = properties.value("EnergyFull").toDouble();
    const double percent = properties.value("Percentage").toDouble();
    return {{"state", state == 1 ? "charging" : state == 2 || state == 3 ? "discharging" : state == 4 ? "full" : "waiting"},
            {"percent", qBound(0, qRound(percent), 100)},
            {"watts", qMax(0.0, properties.value("EnergyRate").toDouble())},
            {"seconds", state == 1 ? properties.value("TimeToFull").toLongLong() : state == 2 ? properties.value("TimeToEmpty").toLongLong() : 0},
            {"health", design > 0 && full > 0 ? qBound(0, qRound(100 * full / design), 100) : -1},
            {"full", full}, {"design", design}, {"cycles", qMax(0, properties.value("ChargeCycles").toInt())},
            {"limitable", properties.value("ChargeThresholdSupported").toBool()},
            {"limited", properties.value("ChargeThresholdEnabled").toBool()},
            {"limit", properties.value("ChargeEndThreshold").toInt()}};
}

void BatteryInfo::find()
{
    const auto bus = QDBusConnection::systemBus();
    auto *watcher = new QDBusPendingCallWatcher(
        bus.asyncCall(call(QStringLiteral("/org/freedesktop/UPower"), service, QStringLiteral("EnumerateDevices")), 2000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *done) {
        const QDBusPendingReply<QList<QDBusObjectPath>> reply = *done;
        done->deleteLater();
        if (reply.isError())
            return;
        for (const auto &device : reply.value()) {
            // Mice and headsets are listed under other names.
            if (device.path().section(u'/', -1).startsWith(QStringLiteral("battery_BAT"))) {
                m_path = device.path();
                refresh();
                return;
            }
        }
    });
}

void BatteryInfo::refresh()
{
    if (!m_live)
        return;
    if (m_path.isEmpty()) {
        find();
        return;
    }
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(
        call(m_path, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"), {service + QStringLiteral(".Device")}), 2000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *done) {
        const QDBusPendingReply<QVariantMap> reply = *done;
        done->deleteLater();
        if (reply.isError()) {
            m_path.clear();
            return;
        }
        const auto next = describe(reply.value());
        if (next != m_state) {
            m_state = next;
            Q_EMIT stateChanged();
        }
    });
}

void BatteryInfo::limitCharge(bool limited)
{
    if (!m_live || m_path.isEmpty())
        return;
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(
        call(m_path, service + QStringLiteral(".Device"), QStringLiteral("EnableChargeThreshold"), {limited}), 30000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *done) {
        done->deleteLater();
        if (done->isError())
            Q_EMIT failed(done->error().message());
        Q_EMIT stateChanged(); // The switch shows what is really set.
        refresh();
    });
}
