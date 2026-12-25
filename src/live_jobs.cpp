#include "live_jobs.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSet>
#include <QStandardPaths>
#include <QUrl>

#include <algorithm>
#include <unistd.h>

namespace {
constexpr qint64 quietStart = 8000; // Short commands come and go without a mention.

QJsonValue plain(const QJsonValue &value)
{
    return value.isObject() && value.toObject().contains("data") ? value.toObject().value("data") : value;
}

bool processExists(qint64 pid)
{
    return pid > 0 && QFileInfo::exists(QStringLiteral("/proc/%1").arg(pid));
}
}

LiveJobs::LiveJobs(bool live, QObject *parent) : QObject(parent)
{
    if (!live)
        return;
    connect(&m_monitor, &QProcess::readyReadStandardOutput, this, [this] {
        m_partial += m_monitor.readAllStandardOutput();
        qsizetype end;
        while ((end = m_partial.indexOf('\n')) >= 0) {
            readMessage(m_partial.left(end));
            m_partial.remove(0, end + 1);
        }
        if (m_partial.size() > 1024 * 1024)
            m_partial.clear();
    });
    connect(&m_monitor, &QProcess::finished, this, [this] {
        if (!m_stopping)
            QTimer::singleShot(15000, this, &LiveJobs::startMonitor);
    });
    startMonitor();
    connect(&m_scan, &QTimer::timeout, this, &LiveJobs::scanProcesses);
    m_scan.start(4000);
    const auto runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    if (!runtime.isEmpty()) {
        const auto directory = QDir(runtime).filePath(QStringLiteral("prizma-jobs"));
        connect(&m_blender, &QTimer::timeout, this, [this, directory] { readAddonStates(directory); });
        m_blender.start(1000);
    }
}

LiveJobs::~LiveJobs()
{
    m_stopping = true;
    m_monitor.kill();
    m_monitor.waitForFinished(500);
}

void LiveJobs::startMonitor()
{
    const auto busctl = QStandardPaths::findExecutable(QStringLiteral("busctl"));
    if (busctl.isEmpty() || m_monitor.state() != QProcess::NotRunning)
        return;
    // Only progress reports are requested; no other traffic on the bus is read.
    m_monitor.start(busctl, {"--user", "monitor", "--json=short",
        "--match=type='method_call',interface='org.kde.JobViewV3'",
        "--match=type='method_call',interface='org.kde.JobViewV2'",
        "--match=type='signal',interface='com.canonical.Unity.LauncherEntry'"});
}

QVariantList LiveJobs::jobs() const
{
    QList<QPair<QString, Job>> sorted;
    for (auto it = m_jobs.cbegin(); it != m_jobs.cend(); ++it) {
        if (it->shown)
            sorted.append({it.key(), it.value()});
    }
    std::sort(sorted.begin(), sorted.end(), [](const auto &a, const auto &b) { return a.second.started > b.second.started; });
    QVariantList rows;
    for (const auto &[id, job] : sorted)
        rows.append(QVariantMap{{"id", id}, {"title", job.title}, {"detail", job.detail}, {"icon", job.icon},
                                {"progress", job.progress}, {"started", job.started}});
    return rows;
}

LiveJobs::Job &LiveJobs::touch(const QString &id, const QString &icon)
{
    auto &job = m_jobs[id];
    if (!job.started) {
        job.started = QDateTime::currentMSecsSinceEpoch();
        job.icon = icon;
    }
    return job;
}

void LiveJobs::end(const QString &id, bool success, const QString &error)
{
    if (!m_jobs.contains(id))
        return;
    const auto job = m_jobs.take(id);
    if (!job.shown)
        return;
    Q_EMIT jobsChanged();
    const auto elapsed = QDateTime::currentMSecsSinceEpoch() - job.started;
    // A copy that finished in a blink needs no announcement.
    if (elapsed >= 2500 || !success || id.startsWith(u"godot:"))
        Q_EMIT finished({{"id", id}, {"title", job.title}, {"icon", job.icon}, {"success", success}, {"elapsed", elapsed}, {"error", error}});
}

void LiveJobs::readMessage(const QByteArray &line)
{
    const auto message = QJsonDocument::fromJson(line).object();
    const auto member = message.value("member").toString();
    const auto data = message.value("payload").toObject().value("data").toArray();
    const auto interface = message.value("interface").toString();
    if (interface == u"com.canonical.Unity.LauncherEntry" && member == u"Update") {
        const auto app = data.at(0).toString();
        const auto values = data.at(1).toObject();
        if (app.isEmpty())
            return;
        // Updates carry only what changed: a number, whether it is shown, or both.
        if (values.contains("count") || values.contains("count-visible")) {
            auto key = app.section(u'/', -1).toLower();
            if (key.endsWith(u".desktop"))
                key.chop(8);
            if (values.contains("count"))
                m_announced[key] = qBound(0, plain(values.value("count")).toInt(), 9999);
            if (values.contains("count-visible")) {
                if (plain(values.value("count-visible")).toBool())
                    m_silent.remove(key);
                else
                    m_silent.insert(key);
            }
            const QVariant count = m_silent.contains(key) ? 0 : m_announced.value(key);
            if (m_counts.value(key) != count) {
                m_counts.insert(key, count);
                Q_EMIT countsChanged();
            }
        }
        if (!values.contains("progress"))
            return;
        const auto id = QStringLiteral("launcher:") + app;
        const auto progress = plain(values.value("progress")).toDouble();
        if (!plain(values.value("progress-visible")).toBool() || progress >= 1) {
            end(id, true);
            return;
        }
        auto &job = touch(id, QStringLiteral("folder"));
        // "application://org.example.Browser.desktop" reads best as "Browser".
        auto name = app.section(u'/', -1);
        if (name.endsWith(u".desktop"))
            name.chop(8);
        job.title = name.section(u'.', -1).left(80);
        job.progress = qBound(0, qRound(progress * 100), 100);
        Q_EMIT jobsChanged();
        return;
    }
    if (!interface.startsWith(u"org.kde.JobView"))
        return;
    const auto id = QStringLiteral("job:") + message.value("path").toString();
    if (member == u"terminate") {
        // V3 passes an error code first, V2 only a message.
        const auto code = data.at(0);
        end(id, code.isDouble() ? code.toInt() == 0 : code.toString().isEmpty());
        return;
    }
    if (member == u"update") {
        const auto values = data.at(0).toObject();
        auto &job = touch(id, QStringLiteral("folder"));
        if (values.contains("title"))
            job.title = plain(values.value("title")).toString().left(200);
        if (values.contains("percent"))
            job.progress = qBound(0, plain(values.value("percent")).toInt(), 100);
        const auto destination = QUrl(plain(values.value("destUrl")).toString());
        if (!destination.fileName().isEmpty())
            job.detail = destination.fileName().left(200);
    } else if (member == u"setPercent") {
        touch(id, QStringLiteral("folder")).progress = qBound(0, data.at(0).toInt(), 100);
    } else if (member == u"setInfoMessage") {
        touch(id, QStringLiteral("folder")).title = data.at(0).toString().left(200);
    } else {
        return;
    }
    auto &job = m_jobs[id];
    if (job.title.isEmpty())
        job.title = tr("Dosya işlemi");
    Q_EMIT jobsChanged();
}

QString LiveJobs::describeCommand(const QStringList &arguments)
{
    if (arguments.isEmpty())
        return {};
    const auto program = QFileInfo(arguments.first()).fileName().toLower();
    if (program.startsWith(u"blender") && (arguments.contains("-b") || arguments.contains("--background"))) {
        const auto file = std::find_if(arguments.cbegin(), arguments.cend(),
            [](const QString &argument) { return argument.endsWith(u".blend", Qt::CaseInsensitive); });
        return tr("Blender render") + (file == arguments.cend() ? QString() : QStringLiteral(" · ") + QFileInfo(*file).fileName());
    }
    if (program.startsWith(u"godot")) {
        for (qsizetype i = 1; i < arguments.size(); ++i) {
            if (arguments.at(i).startsWith(u"--export-") || arguments.at(i) == u"--export")
                return tr("Godot dışa aktarma") + (i + 1 < arguments.size() ? QStringLiteral(" · ") + arguments.at(i + 1).left(80) : QString());
        }
    }
    if (program == u"ffmpeg" && arguments.size() > 2 && !arguments.last().startsWith(u'-') && !arguments.last().contains(u"pipe:"))
        return tr("Video dönüştürme") + QStringLiteral(" · ") + QFileInfo(arguments.last()).fileName().left(80);
    return {};
}

void LiveJobs::scanProcesses()
{
    const auto now = QDateTime::currentMSecsSinceEpoch();
    const auto user = getuid();
    QSet<QString> alive;
    bool changed = false;
    const auto entries = QDir(QStringLiteral("/proc")).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const auto &entry : entries) {
        bool numeric = false;
        entry.fileName().toLongLong(&numeric);
        if (!numeric || entry.ownerId() != user)
            continue;
        QFile file(entry.filePath() + QStringLiteral("/cmdline"));
        if (!file.open(QIODevice::ReadOnly))
            continue;
        QStringList arguments;
        for (const auto &part : file.read(16384).split('\0'))
            arguments.append(QString::fromLocal8Bit(part));
        while (!arguments.isEmpty() && arguments.last().isEmpty())
            arguments.removeLast();
        const auto title = describeCommand(arguments);
        if (title.isEmpty())
            continue;
        // The program tells about this one itself, and knows how it ended.
        if (m_jobs.contains(QStringLiteral("godot:") + entry.fileName()) || m_jobs.contains(QStringLiteral("blender:") + entry.fileName())) {
            m_jobs.remove(QStringLiteral("process:") + entry.fileName());
            continue;
        }
        const auto id = QStringLiteral("process:") + entry.fileName();
        alive.insert(id);
        const bool known = m_jobs.contains(id);
        auto &job = touch(id, QStringLiteral("cpu"));
        if (!known) {
            job.title = title;
            job.shown = false;
        } else if (!job.shown && now - job.started >= quietStart) {
            job.shown = true;
            changed = true;
        }
    }
    const auto known = m_jobs.keys();
    for (const auto &id : known) {
        if (id.startsWith(u"process:") && !alive.contains(id))
            end(id, true);
    }
    if (changed)
        Q_EMIT jobsChanged();
}

void LiveJobs::readAddonStates(const QString &directory)
{
    const QFileInfo info(directory);
    if (!info.isDir() || info.isSymLink())
        return;
    const auto files = QDir(directory).entryInfoList({QStringLiteral("blender-*.json"), QStringLiteral("godot-*.json")}, QDir::Files | QDir::NoSymLinks);
    for (const auto &entry : files) {
        const auto pid = entry.completeBaseName().section(u'-', 1).toLongLong();
        QFile file(entry.filePath());
        if (entry.size() > 8192 || !file.open(QIODevice::ReadOnly))
            continue;
        const auto state = QJsonDocument::fromJson(file.readAll()).object();
        file.close();
        const bool godot = entry.fileName().startsWith(u"godot-");
        const auto id = (godot ? QStringLiteral("godot:") : QStringLiteral("blender:")) + QString::number(pid);
        const auto phase = state.value("state").toString();
        if (phase == u"running" && processExists(pid)) {
            const auto progress = state.value("progress").toInt(-1);
            const auto title = (godot ? tr("Godot dışa aktarma") : tr("Blender render")) + QStringLiteral(" · ") + state.value("file").toString().left(80);
            const bool fresh = !m_jobs.contains(id);
            auto &job = touch(id, godot ? QStringLiteral("gamepad") : QStringLiteral("picture"));
            if (fresh || job.progress != progress || job.title != title) {
                job.progress = progress;
                job.title = title;
                Q_EMIT jobsChanged();
            }
            continue;
        }
        // A quick export can be over before it was ever seen running.
        if (godot && !m_jobs.contains(id) && (phase == u"done" || phase == u"failed"))
            touch(id, QStringLiteral("gamepad")).title = tr("Godot dışa aktarma") + QStringLiteral(" · ") + state.value("file").toString().left(80);
        end(id, phase == u"done", state.value("error").toString().simplified().left(300));
        QFile::remove(entry.filePath());
    }
}
