#include "gemini_sessions.h"

#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QSet>

#include <utility>

namespace {
constexpr qint64 maxDocument = 64 * 1024 * 1024;

void mergeMessage(GeminiSession &session, QHash<QString, qsizetype> &positions, const QJsonObject &message)
{
    const auto id = message.value("id").toString();
    if (id.isEmpty() || message.value("type").toString().isEmpty())
        return;
    const auto existing = positions.constFind(id);
    if (existing != positions.cend()) {
        session.messages[*existing] = message;
        return;
    }
    positions.insert(id, session.messages.size());
    session.messages.append(message);
}

void applyMetadata(GeminiSession &session, QHash<QString, qsizetype> &positions, const QJsonObject &metadata)
{
    if (metadata.value("sessionId").isString())
        session.id = metadata.value("sessionId").toString();
    if (metadata.value("kind").isString())
        session.subagent = metadata.value("kind").toString() == u"subagent";
    if (!metadata.value("messages").isArray())
        return;
    session.messages.clear();
    positions.clear();
    for (const auto &message : metadata.value("messages").toArray())
        mergeMessage(session, positions, message.toObject());
}

void applyPatch(GeminiSession &session, QHash<QString, qsizetype> &positions, const QJsonObject &patch)
{
    const auto replaceContent = [&session, &positions](const QJsonObject &update) {
        const auto existing = positions.constFind(update.value("id").toString());
        if (existing != positions.cend() && update.contains("content"))
            session.messages[*existing].insert("content", update.value("content"));
    };
    replaceContent(patch);
    for (const auto &update : patch.value("updates").toArray())
        replaceContent(update.toObject());

    const auto removals = patch.value("removeIds").toArray();
    const auto order = patch.value("orderIds").toArray();
    if (removals.isEmpty() && order.isEmpty())
        return;

    QSet<QString> removed;
    for (const auto &id : removals)
        removed.insert(id.toString());
    QSet<QString> ordered;
    for (const auto &id : order)
        ordered.insert(id.toString());
    const auto oldMessages = std::exchange(session.messages, {});
    const auto oldPositions = std::exchange(positions, {});
    for (const auto &message : oldMessages) {
        const auto id = message.value("id").toString();
        if (!ordered.contains(id) && !removed.contains(id))
            mergeMessage(session, positions, message);
    }
    for (const auto &entry : order) {
        const auto id = entry.toString();
        const auto position = oldPositions.constFind(id);
        if (position != oldPositions.cend() && !removed.contains(id))
            mergeMessage(session, positions, oldMessages[*position]);
    }
}

qint64 count(const QJsonObject &tokens, const char *key)
{
    return qMax(qint64(0), tokens.value(QLatin1String(key)).toInteger());
}
}

QString geminiHome()
{
    const auto home = qEnvironmentVariable("GEMINI_CLI_HOME");
    return QDir(home.isEmpty() ? QDir::homePath() : home).filePath(QStringLiteral(".gemini"));
}

QFileInfoList geminiSessionFiles(const QString &home, const QDateTime &since)
{
    QFileInfoList result;
    if (home.isEmpty())
        return result;
    const QDir temp(QDir(home).filePath(QStringLiteral("tmp")));
    for (const auto &project : temp.entryList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks)) {
        const QDir chats(temp.filePath(project + QStringLiteral("/chats")));
        for (const auto &file : chats.entryInfoList({QStringLiteral("session-*.json"), QStringLiteral("session-*.jsonl")},
                QDir::Files | QDir::NoSymLinks | QDir::Readable)) {
            if (file.lastModified() >= since)
                result.append(file);
        }
    }
    return result;
}

QHash<QString, QString> geminiProjectPaths(const QString &home)
{
    QFile file(QDir(home).filePath(QStringLiteral("projects.json")));
    QHash<QString, QString> paths;
    if (!file.open(QIODevice::ReadOnly) || file.size() > maxDocument)
        return paths;
    const auto projects = QJsonDocument::fromJson(file.readAll()).object().value("projects").toObject();
    for (auto it = projects.constBegin(); it != projects.constEnd(); ++it) {
        if (QDir::isAbsolutePath(it.key()))
            paths.insert(it.value().toString(), it.key());
    }
    return paths;
}

GeminiSession readGeminiSession(const QFileInfo &info)
{
    GeminiSession session;
    QFile file(info.filePath());
    if (!file.open(QIODevice::ReadOnly))
        return session;
    QHash<QString, qsizetype> positions;

    if (info.suffix() == u"json") {
        if (file.size() > maxDocument)
            return session;
        const auto record = QJsonDocument::fromJson(file.readAll()).object();
        applyMetadata(session, positions, record);
    } else {
        while (!file.atEnd()) {
            const auto line = file.readLine(maxDocument);
            if (!line.endsWith('\n')) {
                // A writer can be halfway through a record, and some attachments can exceed the limit.
                if (file.atEnd())
                    break;
                while (!file.atEnd() && !file.readLine(maxDocument).endsWith('\n')) {}
                continue;
            }
            const auto record = QJsonDocument::fromJson(line).object();
            if (record.value("type").isString()) {
                mergeMessage(session, positions, record);
            } else if (record.value("$rewindTo").isString()) {
                const auto position = positions.value(record.value("$rewindTo").toString(), 0);
                while (session.messages.size() > position)
                    positions.remove(session.messages.takeLast().value("id").toString());
            } else if (record.value("$patch").isObject()) {
                applyPatch(session, positions, record.value("$patch").toObject());
            } else {
                const auto meta = record.value("$set");
                applyMetadata(session, positions, meta.isObject() ? meta.toObject() : record);
            }
        }
    }
    session.valid = !session.id.isEmpty();
    return session;
}

TokenCounts readGeminiUsage(const QString &home, const QDateTime &start)
{
    QHash<QString, TokenCounts> messages;
    const auto end = start.addDays(1);
    for (const auto &file : geminiSessionFiles(home, start)) {
        const auto session = readGeminiSession(file);
        if (!session.valid)
            continue;
        for (const auto &message : session.messages) {
            if (message.value("type").toString() != u"gemini")
                continue;
            const auto at = QDateTime::fromString(message.value("timestamp").toString(), Qt::ISODate);
            const auto tokens = message.value("tokens").toObject();
            if (!at.isValid() || at < start || at >= end || tokens.isEmpty())
                continue;
            TokenCounts counts{count(tokens, "input"), count(tokens, "output")};
            counts.add({count(tokens, "tool"), count(tokens, "thoughts")});
            auto &merged = messages[message.value("id").toString()];
            merged.input = qMax(merged.input, counts.input);
            merged.output = qMax(merged.output, counts.output);
        }
    }
    TokenCounts total;
    for (const auto &counts : messages)
        total.add(counts);
    return total;
}
