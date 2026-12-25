#pragma once

#include <QDateTime>
#include <QFile>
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
// What a log held when it was last read. These files only grow, and reading a whole day of them again every
// minute costs more the longer the day gets.
struct LoggedUsage
{
    QDateTime start, modified;
    qint64 size = -1, offset = 0;
    QHash<QString, TokenCounts> messages;
    QHash<QString, QString> directories, sessions;
    CodexUsage codex;
};
// Both bring the record up to date with the file and return at once if the file has not changed.
void followClaudeLog(QFile &file, const QDateTime &start, LoggedUsage &known);
void followCodexLog(QFile &file, const QDateTime &start, LoggedUsage &known);
UsagePage parseUsagePage(UsageProvider provider, const QJsonObject &report);
