#include "file_search.h"

#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QFile>
#include <QMimeDatabase>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QSignalBlocker>
#include <QUrl>

#include <algorithm>

FileSearch::FileSearch(const QString &root, QObject *parent) : QObject(parent), m_root(root)
{
    m_finder = root.isEmpty() ? QString() : QStandardPaths::findExecutable(QStringLiteral("fd"));
    if (m_finder.isEmpty() && !root.isEmpty())
        m_finder = QStandardPaths::findExecutable(QStringLiteral("fdfind"));
    m_typing.setSingleShot(true);
    m_typing.setInterval(170);
    connect(&m_typing, &QTimer::timeout, this, &FileSearch::start);
    m_limit.setSingleShot(true);
    m_limit.setInterval(2500);
    connect(&m_limit, &QTimer::timeout, &m_process, &QProcess::kill);
    connect(&m_process, &QProcess::started, this, [this] {
        if (m_blocked || m_runningGeneration != m_generation) m_process.kill();
    });
    connect(&m_process, &QProcess::finished, this, [this] {
        m_limit.stop();
        const auto output = m_process.readAllStandardOutput();
        m_process.readAllStandardError();
        // Only the exact request may publish, including partial timeout output.
        if (!m_blocked && m_runningGeneration == m_generation) {
            QStringList paths;
            auto records = output.split('\0');
            // A deadline may kill fd while it writes a path; never offer the
            // unterminated fragment as a complete file reference.
            if (!output.endsWith('\0') && !records.isEmpty()) records.removeLast();
            for (const auto &path : records) {
                if (!path.isEmpty()) paths.append(QFile::decodeName(path));
            }
            const auto ranked = rank(paths, m_runningText, m_root);
            m_runningText.clear();
            publish(ranked);
        } else {
            resumePending();
        }
    });
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart) return;
        m_limit.stop();
        if (m_runningGeneration != m_generation) resumePending();
    });
}

FileSearch::~FileSearch()
{
    m_typing.stop();
    m_limit.stop();
    const QSignalBlocker quiet(&m_process);
    if (m_process.state() != QProcess::NotRunning) {
        m_process.kill();
        m_process.waitForFinished(200);
    }
}

bool FileSearch::canSearch() const
{
    return !m_blocked && !m_finder.isEmpty() && m_text.size() >= 3;
}

void FileSearch::invalidate()
{
    ++m_generation;
    m_runningText.clear();
    m_typing.stop();
    m_limit.stop();
    publish({});
    if (canSearch()) m_typing.start();
    if (m_process.state() != QProcess::NotRunning) m_process.kill();
}

void FileSearch::resumePending()
{
    // If the debounce elapsed while the former request was stopping, start the
    // latest one after that single process has fully released its resources.
    if (!m_typing.isActive() && canSearch()) QTimer::singleShot(0, this, &FileSearch::start);
}

void FileSearch::setBlocked(bool blocked)
{
    if (m_blocked == blocked) return;
    m_blocked = blocked;
    m_text.clear();
    invalidate();
    Q_EMIT blockedChanged();
}

void FileSearch::publish(const QVariantList &results)
{
    if (results != m_results) {
        m_results = results;
        Q_EMIT resultsChanged();
    }
}

void FileSearch::search(const QString &text)
{
    if (m_blocked) return;
    const auto wanted = text.simplified();
    if (wanted == m_text) return;
    m_text = wanted;
    invalidate();
}

void FileSearch::start()
{
    if (!canSearch() || m_typing.isActive() || m_runningGeneration == m_generation
        || m_process.state() != QProcess::NotRunning) return;
    m_runningGeneration = m_generation;
    m_runningText = m_text;
    const auto words = m_runningText.split(u' ', Qt::SkipEmptyParts);
    QStringList arguments{QStringLiteral("--absolute-path"), QStringLiteral("--print0"), QStringLiteral("--color=never"), QStringLiteral("--ignore-case"),
        QStringLiteral("--max-results=300"), QStringLiteral("--type=file"), QStringLiteral("--type=directory"),
        QStringLiteral("--exclude=node_modules"), QStringLiteral("--exclude=__pycache__")};
    for (const auto &word : words.mid(1))
        arguments << QStringLiteral("--and") << QRegularExpression::escape(word);
    arguments << QStringLiteral("--") << QRegularExpression::escape(words.first()) << m_root;
    m_limit.start();
    m_process.start(m_finder, arguments, QIODevice::ReadOnly);
}

QVariantList FileSearch::rank(const QStringList &paths, const QString &text, const QString &home)
{
    struct Hit {
        QString path, name;
        int score;
    };
    QList<Hit> hits;
    const auto root = QDir::cleanPath(home);
    const auto prefix = root.endsWith(u'/') ? root : root + u'/';
    for (auto path : paths) {
        if (!QDir::isAbsolutePath(path) || !QDir::cleanPath(path).startsWith(prefix)) continue;
        while (path.size() > 1 && path.endsWith(u'/'))
            path.chop(1);
        const auto name = path.section(u'/', -1);
        // An exact name beats a beginning, a beginning beats a mention, and shallow beats deep.
        const int match = name.compare(text, Qt::CaseInsensitive) == 0 || QFileInfo(name).completeBaseName().compare(text, Qt::CaseInsensitive) == 0 ? 0
            : name.startsWith(text, Qt::CaseInsensitive) ? 1 : 2;
        hits.append({path, name, match * 100 + int(path.count(u'/')) * 3 + int(name.size()) / 12});
    }
    std::stable_sort(hits.begin(), hits.end(), [](const Hit &a, const Hit &b) { return a.score < b.score; });
    static const QMimeDatabase types;
    QVariantList rows;
    for (const auto &hit : std::as_const(hits)) {
        if (rows.size() >= 12)
            break;
        const QFileInfo info(hit.path);
        auto folder = info.path();
        if (folder == root || folder.startsWith(prefix))
            folder.replace(0, root.size(), QStringLiteral("~"));
        rows.append(QVariantMap{{"path", hit.path}, {"name", hit.name}, {"detail", folder}, {"folder", info.isDir()},
            {"icon", info.isDir() ? QStringLiteral("folder") : types.mimeTypeForFile(hit.name, QMimeDatabase::MatchExtension).iconName()}});
    }
    return rows;
}

bool FileSearch::open(const QString &path, bool folder) const
{
    if (m_blocked) return false;
    const bool offered = std::any_of(m_results.cbegin(), m_results.cend(),
        [&path](const QVariant &row) { return row.toMap().value("path").toString() == path; });
    if (!offered || !QFileInfo::exists(path))
        return false;
    return QDesktopServices::openUrl(QUrl::fromLocalFile(folder ? QFileInfo(path).path() : path));
}
