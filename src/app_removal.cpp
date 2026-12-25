#include "app_removal.h"

#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTemporaryFile>
#include <QUrl>
#include <QtConcurrentRun>

#undef signals
#include <gio/gdesktopappinfo.h>

namespace {
struct Entry { QString exec, name, flatpak; bool hidden = false; };

// Read by hand: GIO refuses an entry whose program is already gone, and that is one people want to be rid of.
Entry readEntry(const QString &file)
{
    Entry entry;
    GKeyFile *keys = g_key_file_new();
    if (g_key_file_load_from_file(keys, QFile::encodeName(file).constData(), G_KEY_FILE_NONE, nullptr)) {
        const auto text = [keys](const char *key) {
            g_autofree char *value = g_key_file_get_locale_string(keys, "Desktop Entry", key, nullptr, nullptr);
            return QString::fromUtf8(value);
        };
        entry = {text("Exec"), text("Name"), text("X-Flatpak"), g_key_file_get_boolean(keys, "Desktop Entry", "NoDisplay", nullptr) != 0};
    }
    g_key_file_free(keys);
    return entry;
}

struct Answer { bool worked = false; QStringList lines; QString error; };

Answer ask(const QString &program, const QStringList &arguments)
{
    if (program.isEmpty())
        return {};
    QProcess process;
    auto environment = QProcessEnvironment::systemEnvironment();
    environment.insert(QStringLiteral("LC_ALL"), QStringLiteral("C.UTF-8"));
    process.setProcessEnvironment(environment);
    process.start(program, arguments);
    if (!process.waitForFinished(15000)) {
        process.kill();
        process.waitForFinished(1000);
        return {};
    }
    return {process.exitStatus() == QProcess::NormalExit && process.exitCode() == 0,
            QString::fromUtf8(process.readAllStandardOutput()).split(u'\n', Qt::SkipEmptyParts), QString::fromUtf8(process.readAllStandardError())};
}

QString programOf(const QString &exec)
{
    const auto words = QProcess::splitCommand(exec);
    for (const auto &word : words) {
        if (word != u"env" && !word.endsWith(u"/env") && !word.contains(u'='))
            return word;
    }
    return {};
}

bool plainName(const QString &name)
{
    static const QRegularExpression shape(QStringLiteral("^[A-Za-z0-9@_+][A-Za-z0-9@._+-]*$"));
    return shape.match(name).hasMatch();
}
}

AppRemoval::AppRemoval(bool live, const QString &tools, QObject *parent) : QObject(parent), m_live(live)
{
    const auto tool = [&tools](const char *name) {
        return tools.isEmpty() ? QStandardPaths::findExecutable(QLatin1String(name)) : QStandardPaths::findExecutable(QLatin1String(name), {tools});
    };
    m_tools = {tool("pacman"), tool("flatpak"), tool("pkexec"), tool("systemd-run")};
}

void AppRemoval::look(const QString &id)
{
    if (!m_live)
        return;
    GDesktopAppInfo *application = g_desktop_app_info_new(id.toUtf8().constData());
    const auto file = application ? QFile::decodeName(g_desktop_app_info_get_filename(application)) : QString();
    if (application)
        g_object_unref(application);
    lookAt(id, file);
}

void AppRemoval::lookAt(const QString &id, const QString &file)
{
    if (!m_live || m_stage == u"removing")
        return;
    m_stage = QStringLiteral("looking");
    m_plan = {{"id", id}};
    Q_EMIT changed();
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcher<QVariantMap>::finished, this, [this, watcher, turn = ++m_turn] {
        watcher->deleteLater();
        if (turn != m_turn)
            return;
        m_plan = watcher->result();
        m_stage = QStringLiteral("ready");
        Q_EMIT changed();
    });
    watcher->setFuture(QtConcurrent::run([tools = m_tools, id, file] { return examine(tools, id, file); }));
}

void AppRemoval::forget()
{
    if (m_stage.isEmpty() || m_stage == u"removing")
        return;
    ++m_turn;
    m_stage.clear();
    m_plan.clear();
    Q_EMIT changed();
}

QVariantMap AppRemoval::examine(const Tools &tools, const QString &id, const QString &file)
{
    QVariantMap plan{{"id", id}, {"file", file}};
    const auto none = [&plan](const char *why) {
        plan.insert("kind", "none");
        plan.insert("why", QLatin1String(why));
        return plan;
    };
    if (file.isEmpty())
        return none("missing");
    if (id == u"prizma-preview.desktop" || id == u"prizma.desktop")
        return none("prizma");
    const auto entry = readEntry(file);
    const auto home = QDir::homePath() + u'/';
    const auto own = QStandardPaths::writableLocation(QStandardPaths::ApplicationsLocation) + u'/';
    const auto ownFile = [&home, &own](const QString &path) { return path.startsWith(home) || path.startsWith(own); };

    if (file.contains(u"/flatpak/exports/")) {
        const auto name = entry.flatpak.isEmpty() ? QFileInfo(file).completeBaseName() : entry.flatpak;
        const auto place = file.startsWith(home) ? QStringLiteral("--user") : QStringLiteral("--system");
        if (tools.flatpak.isEmpty() || !plainName(name))
            return none("unowned");
        plan.insert("kind", "flatpak");
        plan.insert("package", name);
        plan.insert("place", place);
        const auto size = ask(tools.flatpak, {QStringLiteral("info"), place, QStringLiteral("--show-size"), name});
        if (size.worked && !size.lines.isEmpty())
            plan.insert("size", size.lines.first().trimmed().toDouble());
        return plan;
    }
    static const QRegularExpression game(QStringLiteral("steam://rungameid/(\\d+)"));
    if (const auto match = game.match(entry.exec); match.hasMatch()) {
        plan.insert("kind", "steam");
        plan.insert("package", match.captured(1));
        return plan;
    }

    auto owned = file;
    if (ownFile(file)) {
        // A changed copy at home hides the packaged entry of the same name.
        owned.clear();
        for (const auto &folder : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation)) {
            const auto other = QDir(folder).filePath(id);
            if (!ownFile(other) && QFile::exists(other)) {
                owned = other;
                plan.insert("copy", file);
                break;
            }
        }
        if (owned.isEmpty()) {
            plan.insert("kind", "shortcut");
            const auto program = programOf(entry.exec);
            if (program.endsWith(u".appimage", Qt::CaseInsensitive) && program.startsWith(home) && QFileInfo(program).isFile()) {
                plan.insert("program", program);
                plan.insert("size", double(QFileInfo(program).size()));
            }
            return plan;
        }
    }

    if (tools.pacman.isEmpty() || tools.pkexec.isEmpty())
        return none("system");
    const auto owner = ask(tools.pacman, {QStringLiteral("-Qqo"), QFileInfo(owned).canonicalFilePath()});
    const auto package = owner.lines.value(0).trimmed();
    if (!owner.worked || !plainName(package))
        return none("unowned");
    plan.insert("package", package);

    const auto dry = [&tools, &package](const QString &how) {
        return ask(tools.pacman, {how, QStringLiteral("--print"), QStringLiteral("--print-format"), QStringLiteral("%n|%s"), package});
    };
    const auto alone = dry(QStringLiteral("-R"));
    if (!alone.worked) {
        static const QRegularExpression needed(QStringLiteral("required by '?([^\\s']+)"));
        QStringList names;
        for (auto found = needed.globalMatch(alone.lines.join(u'\n') + u'\n' + alone.error); found.hasNext();)
            names.append(found.next().captured(1));
        names.removeDuplicates();
        plan.insert("neededBy", names);
        return none(names.isEmpty() ? "refused" : "needed");
    }
    QVariantList extras;
    double extraSize = 0;
    for (const auto &line : alone.lines + dry(QStringLiteral("-Rs")).lines) {
        const auto name = line.section(u'|', 0, 0).trimmed();
        const auto size = line.section(u'|', 1, 1).toDouble();
        if (name == package) {
            plan.insert("size", size);
        } else if (plainName(name)) {
            extras.append(QVariantMap{{"name", name}, {"size", size}});
            extraSize += size;
        }
    }
    plan.insert("kind", "package");
    plan.insert("extras", extras);
    plan.insert("extraSize", extraSize);
    // One package can hold several programs, such as an office suite.
    QStringList others;
    for (const auto &path : ask(tools.pacman, {QStringLiteral("-Qlq"), package}).lines) {
        if (!path.endsWith(u".desktop") || !path.contains(u"/share/applications/") || QFileInfo(path).fileName() == id)
            continue;
        if (const auto other = readEntry(path); !other.hidden && !other.name.isEmpty())
            others.append(other.name);
    }
    others.removeDuplicates();
    plan.insert("others", others);
    return plan;
}

bool AppRemoval::remove(bool withExtras)
{
    const auto kind = m_plan.value("kind").toString();
    if (!m_live || m_stage != u"ready" || kind.isEmpty() || kind == u"none")
        return false;
    const auto package = m_plan.value("package").toString();
    if (kind == u"steam") {
        // Steam asks once more itself, and takes its entry away when it is done.
        const bool opened = QDesktopServices::openUrl(QUrl(QStringLiteral("steam://uninstall/") + package));
        forget();
        return opened;
    }
    m_stage = QStringLiteral("removing");
    Q_EMIT changed();
    if (kind == u"shortcut") {
        const auto program = m_plan.value("program").toString();
        const bool worked = (program.isEmpty() || QFile::moveToTrash(program)) && QFile::moveToTrash(m_plan.value("file").toString());
        finish(worked ? QString() : QStringLiteral("failed"));
    } else if (kind == u"flatpak") {
        run(m_tools.flatpak, {QStringLiteral("uninstall"), m_plan.value("place").toString(), QStringLiteral("--noninteractive"), QStringLiteral("-y"), package});
    } else {
        // By name and without -s: nothing can go that was not on the list.
        QStringList arguments{m_tools.pacman, QStringLiteral("-R"), QStringLiteral("--noconfirm"), QStringLiteral("--"), package};
        if (withExtras) {
            for (const auto &extra : m_plan.value("extras").toList())
                arguments.append(extra.toMap().value("name").toString());
        }
        run(m_tools.pkexec, arguments);
    }
    return true;
}

void AppRemoval::run(const QString &program, const QStringList &arguments)
{
    // In a scope of its own, writing to a file, and never killed: closing the panel must not cut a removal short.
    auto *process = new QProcess;
    auto *errors = new QTemporaryFile(process);
    if (errors->open())
        process->setStandardErrorFile(errors->fileName());
    process->setStandardOutputFile(QProcess::nullDevice());
    auto environment = QProcessEnvironment::systemEnvironment();
    environment.insert(QStringLiteral("LC_ALL"), QStringLiteral("C.UTF-8"));
    process->setProcessEnvironment(environment);
    connect(process, &QProcess::finished, this, [this, process, errors, asked = program == m_tools.pkexec](int code, QProcess::ExitStatus status) {
        process->deleteLater();
        QFile report(errors->fileName());
        const auto text = report.open(QIODevice::ReadOnly) ? QString::fromUtf8(report.readAll()) : QString();
        if (status == QProcess::NormalExit && code == 0)
            finish({});
        else if (asked && code == 126)
            finish(QStringLiteral("cancelled"));
        else if (asked && code == 127)
            finish(QStringLiteral("refused"));
        else {
            qWarning("could not remove a program: %s", qPrintable(text.trimmed().right(400)));
            finish(text.contains(u"unable to lock database") ? QStringLiteral("busy") : QStringLiteral("failed"));
        }
    });
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            process->deleteLater();
            finish(QStringLiteral("failed"));
        }
    });
    if (m_tools.scope.isEmpty())
        process->start(program, arguments);
    else
        process->start(m_tools.scope, QStringList{QStringLiteral("--user"), QStringLiteral("--scope"), QStringLiteral("--quiet"),
            QStringLiteral("--collect"), QStringLiteral("--slice=app.slice"), program} + arguments);
}

void AppRemoval::finish(const QString &why)
{
    const auto id = m_plan.value("id").toString();
    if (why.isEmpty()) {
        // The changed copy at home would stay behind as an entry that opens nothing.
        if (const auto copy = m_plan.value("copy").toString(); !copy.isEmpty())
            QFile::moveToTrash(copy);
        m_plan.clear();
        m_stage.clear();
    } else {
        m_stage = QStringLiteral("ready"); // Still on the page, to try again.
    }
    Q_EMIT changed();
    if (why.isEmpty())
        Q_EMIT removed(id);
    else
        Q_EMIT failed(id, why);
}
