#include "token_usage.h"
#include "gemini_sessions.h"

#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QJsonDocument>
#include <QMap>
#include <QNetworkReply>
#include <QSet>
#include <QTimeZone>
#include <QTimer>
#include <QUrlQuery>
#include <QtConcurrentRun>

namespace {
QString nameFor(UsageProvider provider)
{
    return provider == UsageProvider::OpenAI ? QStringLiteral("OpenAI") : QStringLiteral("Anthropic");
}

QVariantMap usageRow(const QString &provider, const QString &source, const TokenCounts &counts)
{
    return {{QStringLiteral("name"), provider}, {QStringLiteral("source"), source},
            {QStringLiteral("input"), counts.input}, {QStringLiteral("output"), counts.output}};
}

QString toolHome(const char *variable, const QString &directory)
{
    const auto value = qEnvironmentVariable(variable);
    return value.isEmpty() ? QDir::home().filePath(directory) : value;
}

template<typename Handler>
void readChangedLogs(const QString &root, const QDateTime &start, Handler handle)
{
    QDirIterator files(root, {QStringLiteral("*.jsonl")}, QDir::Files | QDir::Readable | QDir::NoSymLinks,
                       QDirIterator::Subdirectories);
    while (files.hasNext()) {
        const auto path = files.next();
        if (files.fileInfo().lastModified() < start)
            continue;

        QFile file(path);
        if (file.open(QIODevice::ReadOnly))
            handle(file);
    }
}

QString attributionDirectory(const QString &path)
{
    return !path.isEmpty() && QDir::isAbsolutePath(path) ? QDir::cleanPath(path) : QString();
}

// Logs that name different places for one message leave it without a place, whichever is read first.
void agree(QHash<QString, QString> &values, const QString &id, const QString &value)
{
    const auto known = values.find(id);
    if (known == values.end())
        values.insert(id, value);
    else if (known.value() != value)
        known.value().clear();
}

LocalTokenReport localUsage(const QDateTime &start)
{
    // Kept between runs; only one runs at a time.
    static QHash<QString, LoggedUsage> logs;
    QSet<QString> seen;
    const QDir codex(toolHome("CODEX_HOME", QStringLiteral(".codex")));
    QMap<QString, TokenCounts> codexProviders;
    QMap<QString, TokenCounts> projectTotals;
    struct ProjectSessions {
        QMap<QPair<QString, QString>, TokenCounts> rows;
        TokenCounts remaining;
    };
    QHash<QString, ProjectSessions> projectSessions;
    const auto addSession = [&projectSessions](const QString &path, const QString &source,
                                               const QString &session, const TokenCounts &counts) {
        if (path.isEmpty())
            return;
        auto &entry = projectSessions[path];
        const auto key = qMakePair(source, session);
        auto it = entry.rows.find(key);
        if (it != entry.rows.end())
            it.value().add(counts);
        else if (!session.isEmpty() && entry.rows.size() < 12)
            entry.rows[key].add(counts);
        else
            entry.remaining.add(counts);
    };
    QSet<QString> sessions;
    const auto addCodex = [&codexProviders, &projectTotals, &addSession, &sessions, &seen, &start](QFile &file) {
        seen.insert(file.fileName());
        auto &known = logs[file.fileName()];
        followCodexLog(file, start, known);
        const auto &usage = known.codex;
        if (!usage.sessionId.isEmpty()) {
            if (sessions.contains(usage.sessionId))
                return;
            sessions.insert(usage.sessionId);
        }
        if (usage.counts.input || usage.counts.output) {
            codexProviders[usage.provider].add(usage.counts);
            const auto path = attributionDirectory(usage.cwd);
            projectTotals[path].add(usage.counts);
            addSession(path, QStringLiteral("Codex"), usage.sessionId, usage.counts);
        }
    };
    readChangedLogs(codex.filePath(QStringLiteral("sessions")), start, addCodex);
    readChangedLogs(codex.filePath(QStringLiteral("archived_sessions")), start, addCodex);

    QHash<QString, TokenCounts> claudeMessages;
    QHash<QString, QString> claudePaths;
    QHash<QString, QString> claudeSessions;
    const QDir claude(toolHome("CLAUDE_CONFIG_DIR", QStringLiteral(".claude")));
    readChangedLogs(claude.filePath(QStringLiteral("projects")), start, [&claudeMessages, &claudePaths, &claudeSessions, &seen, &start](QFile &file) {
        seen.insert(file.fileName());
        auto &known = logs[file.fileName()];
        followClaudeLog(file, start, known);
        const auto &messages = known.messages;
        for (auto it = known.directories.cbegin(); it != known.directories.cend(); ++it)
            agree(claudePaths, it.key(), it.value());
        for (auto it = known.sessions.cbegin(); it != known.sessions.cend(); ++it)
            agree(claudeSessions, it.key(), it.value());
        for (auto it = messages.cbegin(); it != messages.cend(); ++it) {
            auto &counts = claudeMessages[it.key()];
            counts.input = qMax(counts.input, it.value().input);
            counts.output = qMax(counts.output, it.value().output);
        }
    });

    logs.removeIf([&seen](auto log) { return !seen.contains(log.key()); });

    QVariantList rows;
    for (auto it = codexProviders.cbegin(); it != codexProviders.cend(); ++it) {
        const QString provider = it.key() == u"openai" ? nameFor(UsageProvider::OpenAI)
            : it.key().isEmpty() ? QStringLiteral("Codex") : it.key();
        rows.append(usageRow(provider, QStringLiteral("Codex"), it.value()));
    }
    if (!claudeMessages.isEmpty()) {
        TokenCounts counts;
        for (auto it = claudeMessages.cbegin(); it != claudeMessages.cend(); ++it) {
            counts.add(it.value());
            const auto path = attributionDirectory(claudePaths.value(it.key()));
            projectTotals[path].add(it.value());
            addSession(path, QStringLiteral("Claude Code"), claudeSessions.value(it.key()), it.value());
        }
        rows.append(usageRow(nameFor(UsageProvider::Anthropic), QStringLiteral("Claude Code"), counts));
    }
    const auto gemini = readGeminiUsage(geminiHome(), start);
    if (gemini.input || gemini.output) {
        rows.append(usageRow(QStringLiteral("Google Gemini"), QStringLiteral("Gemini CLI"), gemini));
        projectTotals[QString()].add(gemini);
    }
    QVariantList projects;
    for (auto it = projectTotals.cbegin(); it != projectTotals.cend(); ++it) {
        const auto name = QFileInfo(it.key()).fileName();
        auto row = usageRow(name.isEmpty() && !it.key().isEmpty() ? QStringLiteral("/") : name, {}, it.value());
        const auto &details = projectSessions.value(it.key());
        QVariantList sessions;
        QHash<QString, int> numbers;
        for (auto session = details.rows.cbegin(); session != details.rows.cend(); ++session) {
            const auto &source = session.key().first;
            sessions.append(usageRow(QString::number(++numbers[source]), source, session.value()));
        }
        if (details.remaining.input || details.remaining.output)
            sessions.append(usageRow({}, {}, details.remaining));
        row.insert(QStringLiteral("attributed"), !it.key().isEmpty());
        row.insert(QStringLiteral("path"), it.key());
        row.insert(QStringLiteral("sessions"), sessions);
        projects.append(row);
    }
    return {rows, projects};
}

QUrl usageUrl(UsageProvider provider, const QDateTime &start, const QDateTime &now)
{
    const bool openai = provider == UsageProvider::OpenAI;
    QUrl url(openai ? QStringLiteral("https://api.openai.com/v1/organization/usage/completions")
                    : QStringLiteral("https://api.anthropic.com/v1/organizations/usage_report/messages"));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("bucket_width"), QStringLiteral("1h"));
    query.addQueryItem(QStringLiteral("limit"), QStringLiteral("48"));
    if (openai) {
        query.addQueryItem(QStringLiteral("start_time"), QString::number(start.toSecsSinceEpoch()));
        query.addQueryItem(QStringLiteral("end_time"), QString::number(now.toSecsSinceEpoch()));
    } else {
        query.addQueryItem(QStringLiteral("starting_at"), start.toUTC().toString(Qt::ISODate));
        query.addQueryItem(QStringLiteral("ending_at"), now.toUTC().toString(Qt::ISODate));
    }
    url.setQuery(query);
    return url;
}
}

TokenUsage::TokenUsage(bool readLocal, bool connectAccounts)
    : m_accounts{{
          {UsageProvider::OpenAI, connectAccounts ? qgetenv("PRIZMA_OPENAI_ADMIN_KEY").trimmed() : QByteArray()},
          {UsageProvider::Anthropic, connectAccounts ? qgetenv("PRIZMA_ANTHROPIC_ADMIN_KEY").trimmed() : QByteArray()},
      }}
    , m_readLocal(readLocal)
{
    connect(&m_worker, &QFutureWatcher<LocalTokenReport>::finished, this, [this] {
        if (m_workDay == m_day)
            m_local = m_worker.result();
        Q_EMIT changed();
    });
    connect(&m_promptWorker, &QFutureWatcher<PromptScan>::finished, this, [this] {
        const auto updated = m_promptWorker.result();
        const bool visibleChange = updated.activities != m_activity.activities;
        m_activity = updated;
        if (visibleChange)
            Q_EMIT activityChanged();
    });
    if (m_readLocal) {
        auto *timer = new QTimer(this);
        connect(timer, &QTimer::timeout, this, [this] { refresh(false); });
        timer->start(60000);
        QTimer::singleShot(0, this, [this] { refresh(false); });
        auto *activityTimer = new QTimer(this);
        connect(activityTimer, &QTimer::timeout, this, &TokenUsage::refreshActivity);
        activityTimer->start(2000);
        QTimer::singleShot(0, this, &TokenUsage::refreshActivity);
    }
}

void TokenUsage::refreshActivity()
{
    if (m_promptWorker.isRunning())
        return;
    const auto codex = QDir(toolHome("CODEX_HOME", QStringLiteral(".codex"))).filePath(QStringLiteral("sessions"));
    const auto claude = QDir(toolHome("CLAUDE_CONFIG_DIR", QStringLiteral(".claude"))).filePath(QStringLiteral("projects"));
    m_promptWorker.setFuture(QtConcurrent::run(scanPrompts, codex, claude, QDateTime::currentDateTime(),
                                              m_activity.files, geminiHome()));
}

QVariantList TokenUsage::accounts() const
{
    QVariantList rows;
    for (const auto &account : m_accounts) {
        if (account.key.isEmpty())
            continue;
        auto row = usageRow(nameFor(account.provider), QStringLiteral("API"), account.counts);
        row.insert(QStringLiteral("ready"), account.ready);
        row.insert(QStringLiteral("pending"), account.pending);
        row.insert(QStringLiteral("error"), account.error);
        rows.append(row);
    }
    return rows;
}

bool TokenUsage::refreshing() const
{
    return m_worker.isRunning() || m_accounts[0].pending || m_accounts[1].pending;
}

void TokenUsage::refresh(bool forceAccounts)
{
    const auto now = QDateTime::currentDateTime();
    const auto start = now.date().startOfDay(QTimeZone::systemTimeZone());
    if (m_day != now.date()) {
        m_day = now.date();
        m_local = {};
        for (auto &account : m_accounts) {
            account.checked.invalidate();
            account.ready = false;
            account.counts = {};
            account.error.clear();
        }
    }

    if (m_readLocal && !m_worker.isRunning()) {
        m_workDay = m_day;
        m_worker.setFuture(QtConcurrent::run(localUsage, start));
    }

    for (size_t index = 0; index < m_accounts.size(); ++index) {
        auto &account = m_accounts[index];
        if (account.key.isEmpty() || account.pending || now <= start)
            continue;
        if (!forceAccounts && account.checked.isValid() && account.checked.elapsed() < 300000)
            continue;

        account.checked.start();
        account.pending = true;
        account.error.clear();
        requestPage(index, usageUrl(account.provider, start, now), {}, 1, m_day);
    }
    Q_EMIT changed();
}

void TokenUsage::requestPage(size_t index, QUrl url, TokenCounts total, int page, const QDate &day)
{
    auto &account = m_accounts[index];
    QNetworkRequest request(url);
    request.setTransferTimeout(9000);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    request.setRawHeader("User-Agent", "Prizma/1");
    request.setRawHeader("Accept", "application/json");
    if (account.provider == UsageProvider::OpenAI) {
        request.setRawHeader("Authorization", "Bearer " + account.key);
    } else {
        request.setRawHeader("x-api-key", account.key);
        request.setRawHeader("anthropic-version", "2026-10-21");
    }

    auto *reply = m_network.get(request);
    connect(reply, &QNetworkReply::finished, this, [this, index, url, total, page, day, reply]() mutable {
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        auto &account = m_accounts[index];
        UsagePage report;
        if (status == 200 && reply->error() == QNetworkReply::NoError)
            report = parseUsagePage(account.provider, QJsonDocument::fromJson(reply->readAll()).object());
        reply->deleteLater();

        if (m_day != day) {
            account.pending = false;
            Q_EMIT changed();
            return;
        }
        if (report.valid) {
            total.add(report.counts);
            if (!report.next.isEmpty() && page < 8) {
                QUrlQuery query(url);
                query.removeAllQueryItems(QStringLiteral("page"));
                query.addQueryItem(QStringLiteral("page"), report.next);
                url.setQuery(query);
                requestPage(index, url, total, page + 1, day);
                return;
            }
            if (report.next.isEmpty()) {
                account.ready = true;
                account.counts = total;
            } else {
                account.error = tr("Raporun tamamı alınamadı.");
            }
        } else {
            account.error = status == 401 || status == 403 ? tr("API anahtarının kullanım raporu yetkisi yok.")
                : status == 429 ? tr("Sağlayıcı istek sınırına ulaştı.") : tr("Kullanım raporu alınamadı.");
        }
        account.pending = false;
        Q_EMIT changed();
    });
}
