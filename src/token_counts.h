#pragma once

#include <QDateTime>
#include <QHash>
#include <QIODevice>
#include <QJsonObject>

enum class UsageProvider { OpenAI, Anthropic };

struct TokenCounts
{
    qint64 input = 0;
    qint64 output = 0;

    void add(const TokenCounts &other);
};

struct CodexUsage
{
    QString sessionId;
    QString provider;
    QString cwd;
    TokenCounts counts;
};

struct UsagePage
{
    bool valid = false;
    TokenCounts counts;
    QString next;
};

CodexUsage readCodexUsage(QIODevice &file, const QDateTime &start);
QHash<QString, TokenCounts> readClaudeUsage(QIODevice &file, const QDateTime &start,
                                             QHash<QString, QString> *workingDirectories = nullptr,
                                             QHash<QString, QString> *sessionIds = nullptr);
UsagePage parseUsagePage(UsageProvider provider, const QJsonObject &report);
