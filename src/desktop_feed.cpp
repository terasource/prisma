#include "desktop_feed.h"

#include <QDateTime>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDBusServiceWatcher>
#include <QTextDocumentFragment>

namespace {
const QString service = QStringLiteral("org.freedesktop.Notifications");
const QString path = QStringLiteral("/org/freedesktop/Notifications");
const QString manager = QStringLiteral("org.kde.NotificationManager");
constexpr int maxRows = 100;
}

DesktopFeed::DesktopFeed(bool enabled, QObject *parent) : QObject(parent)
{
    if (!enabled)
        return;
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected() || !bus.registerObject(QStringLiteral("/NotificationWatcher"), this,
                                                   QDBusConnection::ExportScriptableSlots))
        return;
    auto *watcher = new QDBusServiceWatcher(service, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this,
            [this](const QString &, const QString &, const QString &owner) { changeOwner(owner); });
    bus.connect(service, path, service, QStringLiteral("NotificationClosed"),
                this, SLOT(notificationClosed(uint,uint)));
    const QDBusReply<QString> owner = bus.interface()->serviceOwner(service);
    if (owner.isValid())
        changeOwner(owner.value());
}

void DesktopFeed::changeOwner(const QString &owner)
{
    if (m_owner == owner)
        return;
    m_owner = owner;
    // Notification IDs belong to one daemon instance.
    for (int i = m_history.size() - 1; i >= 0; --i) {
        auto row = m_history.at(i).toMap();
        if (row.value("transient").toBool())
            m_history.removeAt(i);
        else {
            row["current"] = false;
            row["actionable"] = false;
            m_history[i] = row;
        }
    }
    Q_EMIT historyChanged();
    if (!owner.isEmpty()) {
        const auto request = QDBusMessage::createMethodCall(owner, path, manager, QStringLiteral("RegisterWatcher"));
        QDBusConnection::sessionBus().asyncCall(request);
    }
}

int DesktopFeed::currentIndex(uint id) const
{
    for (int i = 0; i < m_history.size(); ++i) {
        const auto row = m_history.at(i).toMap();
        if (row.value("current").toBool() && row.value("id").toUInt() == id)
            return i;
    }
    return -1;
}

void DesktopFeed::Notify(uint id, const QString &app, uint replaces, const QString &icon, const QString &summary,
                         const QString &body, const QStringList &actions, const QVariantMap &hints, int)
{
    if (!calledFromDBus() || message().service() != m_owner || !id)
        return;
    const int index = currentIndex(replaces ? replaces : id);
    if (index >= 0)
        m_history.removeAt(index);
    if (!hints.value("x-prizma-prompt").toBool()) {
        bool actionable = false;
        for (int i = 0; i + 1 < actions.size(); i += 2)
            actionable |= actions.at(i) == QStringLiteral("default");
        const QString source = app.isEmpty() ? hints.value("desktop-entry").toString() : app;
        m_history.prepend(QVariantMap{
            {"desktop", true}, {"id", id}, {"receipt", QString::number(++m_receipt)}, {"current", true}, {"actionable", actionable},
            {"transient", hints.value("transient").toBool()}, {"at", QDateTime::currentMSecsSinceEpoch()},
            {"source", source.isEmpty() ? tr("Uygulama") : source.left(200)}, {"summary", summary.left(512)},
            {"icon", icon.contains(u'/') ? QString() : icon.left(128)},
            {"body", QTextDocumentFragment::fromHtml(body.left(8192)).toPlainText().left(2048)}});
        if (m_history.size() > maxRows)
            m_history.removeLast();
    }
    if (index >= 0 || !hints.value("x-prizma-prompt").toBool())
        Q_EMIT historyChanged();
}

void DesktopFeed::CloseNotification(uint id)
{
    if (calledFromDBus() && message().service() == m_owner)
        finish(id);
}

void DesktopFeed::notificationClosed(uint id, uint)
{
    if (calledFromDBus() && message().service() == m_owner)
        finish(id);
}

void DesktopFeed::finish(uint id)
{
    const int index = currentIndex(id);
    if (index < 0)
        return;
    auto row = m_history.at(index).toMap();
    if (row.value("transient").toBool())
        m_history.removeAt(index);
    else {
        row["current"] = false;
        row["actionable"] = false;
        m_history[index] = row;
    }
    Q_EMIT historyChanged();
}

bool DesktopFeed::open(uint id)
{
    const auto index = currentIndex(id);
    if (index < 0) return false;
    return openReceipt(id, m_history.at(index).toMap().value("receipt").toString());
}

bool DesktopFeed::openReceipt(uint id, const QString &receipt)
{
    const auto index = currentIndex(id);
    if (index < 0 || receipt.isEmpty()) return false;
    const auto row = m_history.at(index).toMap();
    if (!row.value("actionable").toBool() || row.value("receipt").toString() != receipt) return false;
    auto action = QDBusMessage::createMethodCall(m_owner, path, manager, QStringLiteral("InvokeAction"));
    action << id << QStringLiteral("default");
    return QDBusConnection::sessionBus().send(action);
}
