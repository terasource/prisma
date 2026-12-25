#include "clip_images.h"

#include <QDir>
#include <QFile>
#include <QImageReader>
#include <QRegularExpression>
#include <QSqlDatabase>
#include <QSqlQuery>

QVariantList klipperImages(const QString &folder, int most)
{
    const QDir root(folder);
    const auto database = root.filePath(QStringLiteral("history3.sqlite"));
    if (!QFile::exists(database))
        return {};
    static const QRegularExpression safe(QStringLiteral("^[0-9a-zA-Z-]{8,80}$"));
    const auto connection = QStringLiteral("prizma-klipper");
    QVariantList images;
    {
        auto store = QSqlDatabase::addDatabase(QStringLiteral("QSQLITE"), connection);
        store.setDatabaseName(database);
        store.setConnectOptions(QStringLiteral("QSQLITE_OPEN_READONLY;QSQLITE_BUSY_TIMEOUT=200"));
        if (store.open()) {
            QSqlQuery query(store);
            query.prepare(QStringLiteral("SELECT m.uuid, a.data_uuid, n.data_uuid FROM main m "
                "JOIN aux a ON a.uuid = m.uuid AND a.mimetype = 'image/png' "
                "LEFT JOIN aux n ON n.uuid = m.uuid AND n.mimetype = 'application/x-kde-suggestedfilename' "
                "ORDER BY COALESCE(m.last_used_time, m.added_time) DESC LIMIT ?"));
            query.addBindValue(most);
            query.exec();
            while (query.next()) {
                const auto entry = query.value(0).toString(), data = query.value(1).toString(), label = query.value(2).toString();
                if (!safe.match(entry).hasMatch() || !safe.match(data).hasMatch())
                    continue;
                const auto place = root.filePath(QStringLiteral("data/") + entry + u'/');
                const auto size = QImageReader(place + data, "png").size();
                if (size.isEmpty())
                    continue;
                QString name;
                QFile file(place + label);
                if (safe.match(label).hasMatch() && file.open(QIODevice::ReadOnly))
                    name = QString::fromUtf8(file.read(300)).simplified().left(120);
                images.append(QVariantMap{{"path", place + data}, {"width", size.width()}, {"height", size.height()}, {"name", name}});
            }
        }
    }
    QSqlDatabase::removeDatabase(connection);
    return images;
}
