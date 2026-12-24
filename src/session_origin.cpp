#include "session_origin.h"

#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSqlDatabase>
#include <QSqlQuery>

QString claudeSessionOrigin(const QString &projects, const QString &session)
{
    const QDir root(projects);
    for (const auto &project : root.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        QFile file(root.filePath(project + u'/' + session + QStringLiteral(".jsonl")));
        if (!file.open(QIODevice::ReadOnly))
            continue;
        // A session can be resumed in another application, so the newest record wins.
        constexpr qint64 window = 512 * 1024;
        if (file.size() > window) {
            file.seek(file.size() - window);
            file.readLine();
        }
        QString origin;
        while (!file.atEnd()) {
            const auto line = file.readLine();
            if (!line.contains("\"entrypoint\""))
                continue;
            const auto value = QJsonDocument::fromJson(line).object().value("entrypoint").toString();
            if (!value.isEmpty())
                origin = value;
        }
        return origin;
    }
    return {};
}

QString codexSessionOrigin(const QString &sessions, const QString &session)
{
    QDirIterator files(sessions, {QStringLiteral("*") + session + QStringLiteral(".jsonl")},
                       QDir::Files | QDir::Readable | QDir::NoSymLinks, QDirIterator::Subdirectories);
    if (!files.hasNext())
        return {};
    QFile file(files.next());
    if (!file.open(QIODevice::ReadOnly))
        return {};
    return QJsonDocument::fromJson(file.readLine()).object().value("payload").toObject().value("originator").toString();
}

bool isT3Origin(const QString &origin)
{
    auto name = origin.toLower();
    name.remove(QRegularExpression(QStringLiteral("[^a-z0-9]")));
    return name.startsWith(u"t3code");
}

QUrl t3ThreadUrl(const QString &userdata, const QString &provider, const QString &session)
{
    const QDir data(userdata);
    QFile identity(data.filePath(QStringLiteral("environment-id")));
    if (!identity.open(QIODevice::ReadOnly))
        return {};
    const auto environment = QString::fromUtf8(identity.readAll()).trimmed();
    static const QRegularExpression safe(QStringLiteral("^[A-Za-z0-9_.-]+$"));
    const auto database = data.filePath(QStringLiteral("statev2.sqlite"));
    if (!safe.match(environment).hasMatch() || !QFile::exists(database))
        return {};

    QString thread;
    const auto connection = QStringLiteral("prizma-t3");
    {
        auto store = QSqlDatabase::addDatabase(QStringLiteral("QSQLITE"), connection);
        store.setDatabaseName(database);
        store.setConnectOptions(QStringLiteral("QSQLITE_OPEN_READONLY;QSQLITE_BUSY_TIMEOUT=300"));
        if (store.open()) {
            QSqlQuery query(store);
            // Same expression as T3 Code's own index, so this stays fast on a large history.
            query.prepare(QStringLiteral(
                "SELECT thread_id FROM orchestration_v2_projection_provider_threads WHERE "
                "CASE WHEN json_valid(payload_json) THEN json_extract(payload_json, '$.nativeThreadRef.nativeId') END = ? "
                "AND thread_id IS NOT NULL ORDER BY driver LIKE ? DESC, updated_at DESC LIMIT 1"));
            query.addBindValue(session);
            query.addBindValue(provider + u'%');
            if (query.exec() && query.next())
                thread = query.value(0).toString();
        }
        store.close();
    }
    QSqlDatabase::removeDatabase(connection);
    if (!safe.match(thread).hasMatch())
        return {};
    return QUrl(QStringLiteral("t3code://threads/%1/%2").arg(environment, thread));
}
