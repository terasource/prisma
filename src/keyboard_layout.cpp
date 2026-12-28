#include "keyboard_layout.h"
#include <QDBusConnectionInterface>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QRegularExpression>

namespace {
const QString keyboardService = QStringLiteral("org.kde.keyboard");
const QString kwinService = QStringLiteral("org.kde.KWin");
const QString path = QStringLiteral("/Layouts");
const QString interface = QStringLiteral("org.kde.KeyboardLayouts");
constexpr int timeout = 500;
QDBusMessage query(const QString &owner, const QString &method)
{
    auto msg = QDBusMessage::createMethodCall(owner, path, interface, method);
    msg.setAutoStartService(false);
    return msg;
}
QVariantList rowsOf(const QList<KeyboardLayoutNames> &layouts)
{
    QVariantList rows;
    if (layouts.isEmpty() || layouts.size() > 32) return rows;
    for (const auto &layout : layouts) {
        const auto valid = [](const QString &s, int maximum) {
            return s.size() <= maximum && !s.contains(QRegularExpression(QStringLiteral("[\\x00-\\x1f\\x7f]")));
        };
        if (!valid(layout.shortName, 32) || layout.shortName.isEmpty()
            || !valid(layout.displayName, 64) || !valid(layout.longName, 256)) return {};
        const auto code = (layout.displayName.isEmpty() ? layout.shortName : layout.displayName).toUpper();
        rows.append(QVariantMap{{"index",rows.size()}, {"code",code.left(8)},
            {"name",layout.longName.isEmpty() ? layout.shortName : layout.longName},
            {"shortName",layout.shortName},{"displayName",layout.displayName}});
    }
    return rows;
}
}
QDBusArgument &operator<<(QDBusArgument &a, const KeyboardLayoutNames &n)
{
    a.beginStructure();
    a << n.shortName << n.displayName << n.longName;
    a.endStructure();
    return a;
}
const QDBusArgument &operator>>(const QDBusArgument &a, KeyboardLayoutNames &n)
{
    a.beginStructure();
    a >> n.shortName >> n.displayName >> n.longName;
    a.endStructure();
    return a;
}

KeyboardLayouts::KeyboardLayouts(bool live, const QDBusConnection &bus, QObject *parent)
    : QObject(parent), m_bus(bus), m_live(live)
{
    if (!m_live || !m_bus.isConnected()) return;
    qDBusRegisterMetaType<KeyboardLayoutNames>();
    qDBusRegisterMetaType<QList<KeyboardLayoutNames>>();
    auto *watcher = new QDBusServiceWatcher(keyboardService, m_bus,
        QDBusServiceWatcher::WatchForOwnerChange, this);
    watcher->addWatchedService(kwinService);
    connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this, [this] { refresh(); });
    m_bus.connect(keyboardService, path, interface, "layoutChanged", this, SLOT(layoutChanged(uint)));
    m_bus.connect(keyboardService, path, interface, "layoutListChanged", this, SLOT(refresh()));
    refresh();
}
QString KeyboardLayouts::owner() const
{
    if (!m_live || !m_bus.isConnected() || !m_bus.interface()) return {};
    const auto keyboard = m_bus.interface()->serviceOwner(keyboardService);
    const auto kwin = m_bus.interface()->serviceOwner(kwinService);
    if (!keyboard.isValid() || !kwin.isValid() || keyboard.value() != kwin.value()
        || !keyboard.value().startsWith(':')) return {};
    return keyboard.value();
}
void KeyboardLayouts::readSnapshot(const QString &target, ReadResult finished)
{
    if (target.isEmpty()) { finished({}, {}, -1); return; }
    auto *list = new QDBusPendingCallWatcher(m_bus.asyncCall(query(target, "getLayoutsList"), timeout), this);
    connect(list, &QDBusPendingCallWatcher::finished, this, [this,target,finished](QDBusPendingCallWatcher *watcher) {
        QDBusPendingReply<QList<KeyboardLayoutNames>> reply = *watcher;
        watcher->deleteLater();
        const auto rows = reply.isValid() ? rowsOf(reply.value()) : QVariantList{};
        if (rows.isEmpty() || owner() != target) { finished({}, {}, -1); return; }
        auto *index = new QDBusPendingCallWatcher(m_bus.asyncCall(query(target, "getLayout"), timeout), this);
        connect(index, &QDBusPendingCallWatcher::finished, this, [this,target,rows,finished](QDBusPendingCallWatcher *w) {
            QDBusPendingReply<uint> reply = *w;
            w->deleteLater();
            if (!reply.isValid() || reply.value() >= uint(rows.size()) || owner() != target) { finished({}, {}, -1); return; }
            finished(target, rows, int(reply.value()));
        });
    });
}
void KeyboardLayouts::publish(const QString &target, const QVariantList &rows, int active)
{
    m_owner = target;
    const bool valid = !target.isEmpty() && active >= 0 && active < rows.size();
    const auto revision = QString::number(++m_epoch);
    const auto current = valid ? rows.at(active).toMap() : QVariantMap{};
    m_state = {{"available",valid},{"rows",rows},{"active",active},{"revision",revision},
        {"code",current.value("code")},{"name",current.value("name")},{"busy",m_busy}};
    Q_EMIT changed();
}
void KeyboardLayouts::refresh()
{
    if (!m_live) return;
    // Invalidate in-flight reads on owner/config/layout signal. Coalesce a
    // signal storm and never issue unbounded parallel bus requests.
    ++m_epoch;
    if (m_busy || m_reading) { m_again = true; return; }
    const auto target = owner();
    publish({}, {}, -1);
    m_reading = true;
    const auto epoch = m_epoch;
    readSnapshot(target, [this,epoch](const QString &resolved,const QVariantList &rows,int active){
        m_reading = false;
        if (epoch == m_epoch) publish(resolved,rows,active);
        if (m_again) { m_again = false; refresh(); }
    });
}
void KeyboardLayouts::layoutChanged(uint)
{
    refresh();
}
bool KeyboardLayouts::select(const QString &revision, int index)
{
    const auto rows = m_state.value("rows").toList();
    const auto active = m_state.value("active").toInt();
    const auto target = owner();
    if (!m_live || m_busy || m_reading || !m_state.value("available").toBool() || target.isEmpty()
        || m_owner != target || revision != m_state.value("revision").toString()
        || revision != QString::number(m_epoch) || index < 0 || index >= rows.size() || index == active) return false;
    m_busy = true;
    m_state["busy"] = true;
    Q_EMIT changed();
    const auto epoch = m_epoch;
    readSnapshot(target, [this,target,rows,active,index,epoch](const QString &resolved,const QVariantList &fresh,int current){
        if (resolved != target || fresh != rows || current != active || epoch != m_epoch || owner() != target) {
            m_busy = false;
            refresh();
            Q_EMIT actionFailed();
            return;
        }
        auto msg = query(target, "setLayout");
        msg << uint(index);
        auto *call = new QDBusPendingCallWatcher(m_bus.asyncCall(msg, timeout), this);
        connect(call, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w){
            QDBusPendingReply<bool> reply = *w;
            w->deleteLater();
            m_busy = false;
            m_again = false;
            refresh();
            if (!reply.isValid() || !reply.value()) Q_EMIT actionFailed();
        });
    });
    return true;
}
