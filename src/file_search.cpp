#include "file_search.h"

#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QMimeDatabase>
#include <QRegularExpression>
#include <QStandardPaths>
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
    connect(&m_process, &QProcess::finished, this, [this] {
        m_limit.stop();
        // Whatever was found before the time limit is still useful.
        const auto lines = QString::fromUtf8(m_process.readAllStandardOutput()).split(u'\n', Qt::SkipEmptyParts);
        publish(rank(lines, m_text, m_root));
    });
}

FileSearch::~FileSearch()
{
    stop();
}

void FileSearch::stop()
{
    m_limit.stop();
    if (m_process.state() != QProcess::NotRunning) {
        const QSignalBlocker quiet(&m_process);
        m_process.kill();
        m_process.waitForFinished(200);
    }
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
    const auto wanted = text.simplified();
    if (wanted == m_text)
        return;
    m_text = wanted;
    if (wanted.size() < 3 || m_finder.isEmpty()) {
        m_typing.stop();
        stop();
        publish({});
        return;
    }
    m_typing.start();
}

void FileSearch::start()
{
    stop();
    const auto words = m_text.split(u' ', Qt::SkipEmptyParts);
    QStringList arguments{QStringLiteral("--absolute-path"), QStringLiteral("--color=never"), QStringLiteral("--ignore-case"),
        QStringLiteral("--max-results=300"), QStringLiteral("--type=file"), QStringLiteral("--type=directory"),
        QStringLiteral("--exclude=node_modules"), QStringLiteral("--exclude=__pycache__")};
    for (const auto &word : words.mid(1))
        arguments << QStringLiteral("--and") << QRegularExpression::escape(word);
    arguments << QStringLiteral("--") << QRegularExpression::escape(words.first()) << m_root;
    m_process.start(m_finder, arguments, QIODevice::ReadOnly);
    m_limit.start();
}

QVariantList FileSearch::rank(const QStringList &paths, const QString &text, const QString &home)
{
    struct Hit {
        QString path, name;
        int score;
    };
    QList<Hit> hits;
    for (auto path : paths) {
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
        if (folder.startsWith(home))
            folder.replace(0, home.size(), QStringLiteral("~"));
        rows.append(QVariantMap{{"path", hit.path}, {"name", hit.name}, {"detail", folder}, {"folder", info.isDir()},
            {"icon", info.isDir() ? QStringLiteral("folder") : types.mimeTypeForFile(hit.name, QMimeDatabase::MatchExtension).iconName()}});
    }
    return rows;
}

bool FileSearch::open(const QString &path, bool folder) const
{
    const bool offered = std::any_of(m_results.cbegin(), m_results.cend(),
        [&path](const QVariant &row) { return row.toMap().value("path").toString() == path; });
    if (!offered || !QFileInfo::exists(path))
        return false;
    return QDesktopServices::openUrl(QUrl::fromLocalFile(folder ? QFileInfo(path).path() : path));
}
