#pragma once

#include "token_counts.h"

#include <QFileInfoList>
#include <QList>

struct GeminiSession
{
    QString id;
    bool subagent = false;
    bool valid = false;
    QList<QJsonObject> messages;
};

QString geminiHome();
QFileInfoList geminiSessionFiles(const QString &home, const QDateTime &since);
QHash<QString, QString> geminiProjectPaths(const QString &home);
GeminiSession readGeminiSession(const QFileInfo &file);
TokenCounts readGeminiUsage(const QString &home, const QDateTime &start);
