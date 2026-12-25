#include "project_tools.h"

#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <QtConcurrentRun>

namespace {
const QString addonPath = QStringLiteral("/addons/prizma/plugin.cfg");
const QString addonResource = QStringLiteral("res://addons/prizma/plugin.cfg");

QString git(const QString &path, const QStringList &arguments)
{
    QProcess process;
    // Reading must never wait for a password or take a lock from the user's own git.
    auto environment = QProcessEnvironment::systemEnvironment();
    environment.insert(QStringLiteral("GIT_OPTIONAL_LOCKS"), QStringLiteral("0"));
    environment.insert(QStringLiteral("GIT_TERMINAL_PROMPT"), QStringLiteral("0"));
    process.setProcessEnvironment(environment);
    process.start(QStringLiteral("git"), QStringList{QStringLiteral("-C"), path} + arguments);
    if (!process.waitForFinished(3000)) {
        process.kill();
        process.waitForFinished(300);
        return {};
    }
    return process.exitCode() == 0 ? QString::fromUtf8(process.readAllStandardOutput()) : QString();
}

QString readText(const QString &path)
{
    QFile file(path);
    return file.size() < 4 * 1024 * 1024 && file.open(QIODevice::ReadOnly) ? QString::fromUtf8(file.readAll()) : QString();
}

QVariantMap inspect(const QString &path)
{
    const bool exists = QFileInfo(path).isDir();
    QVariantMap info{{"path", path}, {"exists", exists}, {"changes", 0}};
    if (!exists)
        return info;
    info.insert(ProjectTools::parseStatus(git(path, {"status", "--porcelain=v1", "--branch"})));
    if (info.contains("branch"))
        info.insert("commit", git(path, {"log", "-1", "--format=%s"}).trimmed().left(200));
    const auto project = readText(path + QStringLiteral("/project.godot"));
    info.insert("godot", !project.isEmpty());
    info.insert("addon", QFile::exists(path + addonPath) && project.contains(addonResource));
    return info;
}
}

QVariantMap ProjectTools::parseStatus(const QString &status)
{
    static const QRegularExpression head(QStringLiteral("^## (?:No commits yet on )?(.+?)(?:\\.\\.\\.\\S+)?(?: \\[.*\\])?$"));
    const auto lines = status.split(u'\n', Qt::SkipEmptyParts);
    const auto match = lines.isEmpty() ? QRegularExpressionMatch() : head.match(lines.first());
    if (!match.hasMatch())
        return {};
    return {{"branch", match.captured(1).left(100)}, {"changes", int(lines.size()) - 1}};
}

void ProjectTools::look(const QString &path)
{
    m_wanted = path;
    if (path.isEmpty() || !QDir::isAbsolutePath(path))
        return;
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcher<QVariantMap>::finished, this, [this, watcher, path] {
        watcher->deleteLater();
        if (path != m_wanted || m_info == watcher->result())
            return;
        m_info = watcher->result();
        Q_EMIT infoChanged();
    });
    watcher->setFuture(QtConcurrent::run(inspect, path));
}

bool ProjectTools::open(const QString &path, const QString &kind) const
{
    if (!QDir::isAbsolutePath(path) || !QFileInfo(path).isDir())
        return false;
    if (kind == u"folder")
        return QDesktopServices::openUrl(QUrl::fromLocalFile(path));
    if (kind == u"terminal")
        return QProcess::startDetached(QStringLiteral("konsole"), {QStringLiteral("--workdir"), path});
    if (kind == u"godot" && QFile::exists(path + QStringLiteral("/project.godot")))
        return QProcess::startDetached(QStringLiteral("godot"), {QStringLiteral("--editor"), QStringLiteral("--path"), path});
    return false;
}

QString ProjectTools::enableAddon(const QString &project)
{
    if (!project.contains(QStringLiteral("config_version=")))
        return {};
    if (project.contains(addonResource))
        return project;
    static const QRegularExpression section(QStringLiteral("^\\[editor_plugins\\][ \\t]*$"), QRegularExpression::MultilineOption);
    static const QRegularExpression enabled(QStringLiteral("^enabled=PackedStringArray\\(([^()]*)\\)[ \\t]*$"), QRegularExpression::MultilineOption);
    const auto quoted = u'"' + addonResource + u'"';
    auto result = project;
    const auto place = section.match(project);
    if (!place.hasMatch()) {
        if (!result.endsWith(u'\n'))
            result += u'\n';
        return result + QStringLiteral("\n[editor_plugins]\n\nenabled=PackedStringArray(") + quoted + QStringLiteral(")\n");
    }
    auto end = project.indexOf(QStringLiteral("\n["), place.capturedEnd());
    if (end < 0)
        end = project.size();
    const auto list = enabled.match(project, place.capturedEnd());
    if (list.hasMatch() && list.capturedStart() < end) {
        const auto before = list.captured(1).trimmed();
        result.replace(list.capturedStart(1), list.capturedLength(1), before.isEmpty() ? quoted : before + QStringLiteral(", ") + quoted);
        return result;
    }
    // An unknown way of writing the list is better left alone.
    if (project.mid(place.capturedEnd(), end - place.capturedEnd()).contains(QStringLiteral("enabled")))
        return {};
    return result.insert(place.capturedEnd(), QStringLiteral("\n\nenabled=PackedStringArray(") + quoted + QStringLiteral(")"));
}

bool ProjectTools::installGodotAddon(const QString &path)
{
    const auto file = path + QStringLiteral("/project.godot");
    if (!QDir::isAbsolutePath(path) || QFileInfo(file).isSymLink())
        return false;
    const auto before = readText(file);
    const auto after = enableAddon(before);
    const auto folder = path + QStringLiteral("/addons/prizma");
    if (after.isEmpty() || !QDir().mkpath(folder))
        return false;
    for (const auto *name : {"plugin.cfg", "plugin.gd"}) {
        QFile source(QStringLiteral(":/integration/godot/") + QLatin1String(name));
        QSaveFile target(folder + u'/' + QLatin1String(name));
        if (!source.open(QIODevice::ReadOnly) || !target.open(QIODevice::WriteOnly))
            return false;
        target.write(source.readAll());
        if (!target.commit())
            return false;
    }
    if (after != before) {
        const auto copy = file + QStringLiteral(".prizma-yedek");
        if (!QFile::exists(copy) && !QFile::copy(file, copy))
            return false;
        QSaveFile target(file);
        if (!target.open(QIODevice::WriteOnly))
            return false;
        target.write(after.toUtf8());
        if (!target.commit())
            return false;
    }
    look(path);
    return true;
}
