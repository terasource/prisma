#include "tray_items.h"

#include <QBuffer>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QDir>
#include <QFileInfo>
#include <QImage>
#include <QRegularExpression>
#include <QtEndian>

#include <algorithm>
#include <memory>

namespace {
const QString itemInterface = QStringLiteral("org.kde.StatusNotifierItem");
const QString propertiesInterface = QStringLiteral("org.freedesktop.DBus.Properties");

QPair<QString, QString> address(const QString &id)
{
    const auto slash = id.indexOf(u'/');
    return slash < 0 ? QPair{id, QStringLiteral("/StatusNotifierItem")} : QPair{id.left(slash), id.mid(slash)};
}

QImage largest(const QVariant &value)
{
    QImage best;
    if (!value.canConvert<QDBusArgument>())
        return best;
    const auto argument = value.value<QDBusArgument>();
    if (argument.currentType() != QDBusArgument::ArrayType)
        return best;
    argument.beginArray();
    while (!argument.atEnd()) {
        int width = 0, height = 0;
        QByteArray data;
        argument.beginStructure();
        argument >> width >> height >> data;
        argument.endStructure();
        if (width < 1 || height < 1 || width > 512 || height > 512 || data.size() < qsizetype(width) * height * 4 || width <= best.width())
            continue;
        QImage image(width, height, QImage::Format_ARGB32);
        for (int y = 0; y < height; ++y)
            qFromBigEndian<quint32>(data.constData() + qsizetype(y) * width * 4, width, image.scanLine(y));
        best = image;
    }
    argument.endArray();
    return best;
}
}

TrayItems::TrayItems(bool live, QObject *parent) : QObject(parent), m_live(live)
{
    if (!live)
        return;
    for (const auto *signal : {"StatusNotifierItemRegistered", "StatusNotifierItemUnregistered"})
        QDBusConnection::sessionBus().connect(QString(), QStringLiteral("/StatusNotifierWatcher"), QStringLiteral("org.kde.StatusNotifierWatcher"),
            QLatin1String(signal), this, SLOT(refresh()));
}

QString TrayItems::programName(const QString &id, const QString &title)
{
    static const QRegularExpression ending(QStringLiteral("[_-](?:status[_-]icon(?:[_-]?\\d+)?|client|tray|indicator)$"), QRegularExpression::CaseInsensitiveOption);
    const auto clean = QString(id).remove(ending).simplified();
    const auto name = title.simplified();
    // Some write whole reports into their title.
    return (!name.isEmpty() && name.size() <= 28 ? name : !clean.isEmpty() ? clean : name).left(60);
}

QVariantMap TrayItems::describe(const QString &id, const QVariantMap &properties)
{
    const auto text = [&properties](const char *key) { return properties.value(QLatin1String(key)).toString(); };
    auto icon = text("IconName");
    if (const auto folder = text("IconThemePath"); !folder.isEmpty() && !icon.isEmpty() && !QDir::isAbsolutePath(icon)) {
        for (const auto *ending : {".png", ".svg"}) {
            const auto file = QDir(folder).filePath(icon + QLatin1String(ending));
            if (QFileInfo(file).isFile()) {
                icon = file;
                break;
            }
        }
    }
    QString picture;
    if (icon.isEmpty()) {
        const auto image = largest(properties.value(QStringLiteral("IconPixmap")));
        QByteArray png;
        QBuffer buffer(&png);
        if (!image.isNull() && buffer.open(QIODevice::WriteOnly) && image.save(&buffer, "PNG"))
            picture = QStringLiteral("data:image/png;base64,") + QString::fromLatin1(png.toBase64());
    }
    // Bus registrations commonly change on restart. Only a stable protocol Id may be pinned.
    const auto key = text("Id");
    static const QRegularExpression safeId(QStringLiteral("^[A-Za-z0-9][A-Za-z0-9_.-]{0,95}$"));
    return {{"id", id}, {"pinKey", safeId.match(key).hasMatch() ? key : QString{}}, {"name", programName(text("Id"), text("Title"))}, {"icon", icon}, {"picture", picture}};
}

void TrayItems::refresh()
{
    if (!m_live)
        return;
    const int round = ++m_round;
    auto bus = QDBusConnection::sessionBus();
    auto message = QDBusMessage::createMethodCall(QStringLiteral("org.kde.StatusNotifierWatcher"), QStringLiteral("/StatusNotifierWatcher"),
        propertiesInterface, QStringLiteral("Get"));
    message << QStringLiteral("org.kde.StatusNotifierWatcher") << QStringLiteral("RegisteredStatusNotifierItems");
    message.setAutoStartService(false);
    auto *list = new QDBusPendingCallWatcher(bus.asyncCall(message, 1500), this);
    connect(list, &QDBusPendingCallWatcher::finished, this, [this, bus, round](QDBusPendingCallWatcher *call) {
        call->deleteLater();
        const QDBusPendingReply<QDBusVariant> reply = *call;
        if (round != m_round)
            return;
        if (reply.isError()) {
            if (!m_items.isEmpty()) { m_items.clear(); Q_EMIT itemsChanged(); }
            return;
        }
        const auto ids = reply.value().variant().toStringList().mid(0, 40);
        struct Round { QVariantMap found; qsizetype left; };
        const auto batch = std::make_shared<Round>(Round{{}, ids.size()});
        const auto finish = [this, ids, batch, round] {
            if (round != m_round)
                return;
            QVariantList items;
            for (const auto &id : ids) {
                if (batch->found.contains(id))
                    items.append(batch->found.value(id));
            }
            if (items != m_items) {
                m_items = items;
                Q_EMIT itemsChanged();
            }
        };
        if (ids.isEmpty())
            finish();
        for (const auto &id : ids) {
            const auto [service, path] = address(id);
            auto ask = QDBusMessage::createMethodCall(service, path, propertiesInterface, QStringLiteral("GetAll"));
            ask << itemInterface;
            auto *one = new QDBusPendingCallWatcher(bus.asyncCall(ask, 1500), this);
            connect(one, &QDBusPendingCallWatcher::finished, this, [id, batch, finish](QDBusPendingCallWatcher *answer) {
                answer->deleteLater();
                const QDBusPendingReply<QVariantMap> properties = *answer;
                if (!properties.isError() && properties.value().value(QStringLiteral("Status")).toString() != u"Passive")
                    batch->found.insert(id, describe(id, properties.value()));
                if (--batch->left == 0)
                    finish();
            });
        }
    });
}

void TrayItems::activate(const QString &id)
{
    const bool known = std::any_of(m_items.cbegin(), m_items.cend(), [&id](const QVariant &item) { return item.toMap().value("id") == id; });
    if (!m_live || !known)
        return;
    const auto [service, path] = address(id);
    auto message = QDBusMessage::createMethodCall(service, path, itemInterface, QStringLiteral("Activate"));
    message << 0 << 0;
    message.setAutoStartService(false);
    QDBusConnection::sessionBus().asyncCall(message, 3000);
}
