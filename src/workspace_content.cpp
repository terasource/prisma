#include "workspace_content.h"

#include "browser_sessions.h"

#include <KConfig>
#include <KConfigGroup>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDBusVariant>
#include <QDateTime>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QLocalSocket>
#include <QProcess>
#include <QSet>
#include <QSettings>
#include <QStandardPaths>
#include <QThread>
#include <QXmlStreamReader>

#include <algorithm>
#include <cmath>
#include <functional>

namespace {
QString appKind(const QJsonObject &window)
{
    const auto app = window.value("app").toString();
    if (app == u"firefox" || app == u"firefox-esr" || app == u"org.mozilla.firefox") return QStringLiteral("firefox");
    if (app == u"google-chrome" || app == u"google-chrome-stable" || app == u"com.google.chrome") return QStringLiteral("chrome");
    if (app == u"chromium" || app == u"chromium-browser" || app == u"org.chromium.chromium") return QStringLiteral("chromium");
    if (app == u"org.kde.kate" || app == u"kate") return QStringLiteral("kate");
    if (app == u"org.kde.konsole" || app == u"konsole") return QStringLiteral("konsole");
    return {};
}

QByteArray checkpoint(const QString &name)
{
    constexpr auto maximum = 32 * 1024 * 1024;
    QFile file(name);
    if (!file.open(QIODevice::ReadOnly) || file.size() > maximum) {
        return {};
    }
    return file.read(maximum);
}

QStringList firefoxProfiles()
{
    const auto config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    const QStringList roots{config + QStringLiteral("/mozilla/firefox"), QDir::homePath() + QStringLiteral("/.mozilla/firefox")};
    QStringList profiles;
    for (const auto &root : roots) {
        const QSettings ini(root + QStringLiteral("/profiles.ini"), QSettings::IniFormat);
        for (const auto &section : ini.childGroups()) {
            if (!section.startsWith(u"Profile")) {
                continue;
            }
            const auto path = ini.value(section + QStringLiteral("/Path")).toString();
            if (path.isEmpty()) {
                continue;
            }
            const auto directory = ini.value(section + QStringLiteral("/IsRelative"), 1).toInt()
                ? QDir(root).filePath(path) : path;
            const auto canonical = QFileInfo(directory).canonicalFilePath();
            if (!canonical.isEmpty() && QFileInfo(canonical).isDir()) {
                profiles.append(canonical);
            }
        }
    }
    profiles.removeDuplicates();
    return profiles;
}

QDir chromiumData(const QString &kind)
{
    const auto config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    return QDir(config + (kind == u"chrome" ? QStringLiteral("/google-chrome") : QStringLiteral("/chromium")));
}

QStringList chromiumProfiles(const QString &kind)
{
    QStringList result;
    for (const auto &name : chromiumData(kind).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        if (name == u"Default" || name.startsWith(u"Profile ")) {
            result.append(name);
        }
    }
    return result;
}

QList<BrowserWindow> browserWindows(const QString &kind)
{
    QList<BrowserWindow> output;
    if (kind == u"firefox") {
        for (const auto &profile : firefoxProfiles()) {
            auto windows = readFirefoxWindows(checkpoint(profile + QStringLiteral("/sessionstore-backups/recovery.jsonlz4")));
            if (windows.isEmpty()) {
                windows = readFirefoxWindows(checkpoint(profile + QStringLiteral("/sessionstore.jsonlz4")));
            }
            for (auto &window : windows) {
                window.profile = profile;
            }
            output.append(windows);
        }
    } else {
        const auto root = chromiumData(kind);
        for (const auto &profile : chromiumProfiles(kind)) {
            const QDir sessions(root.filePath(profile + QStringLiteral("/Sessions")));
            const auto files = sessions.entryList({QStringLiteral("Session_*")}, QDir::Files, QDir::Time);
            for (const auto &file : files.mid(0, 2)) {
                auto windows = readChromiumWindows(checkpoint(sessions.filePath(file)));
                if (!windows.isEmpty()) {
                    for (auto &window : windows) {
                        window.profile = profile;
                    }
                    output.append(windows);
                    break;
                }
            }
        }
    }
    return output;
}

QDateTime latestBrowserCheckpoint(const QString &kind)
{
    QDateTime latest;
    if (kind == u"firefox") {
        for (const auto &profile : firefoxProfiles()) {
            for (const auto &name : {"/sessionstore-backups/recovery.jsonlz4", "/sessionstore.jsonlz4"}) {
                latest = qMax(latest, QFileInfo(profile + QString::fromLatin1(name)).lastModified());
            }
        }
    } else {
        for (const auto &profile : chromiumProfiles(kind)) {
            const QDir sessions(chromiumData(kind).filePath(profile + QStringLiteral("/Sessions")));
            const auto files = sessions.entryInfoList({QStringLiteral("Session_*")}, QDir::Files, QDir::Time);
            if (!files.isEmpty()) {
                latest = qMax(latest, files.first().lastModified());
            }
        }
    }
    return latest;
}

QList<BrowserWindow> browserReplyWindows(const QJsonArray &entries, const QString &kind)
{
    const auto profiles = kind == u"firefox" ? firefoxProfiles() : chromiumProfiles(kind);
    const auto stored = profiles.size() > 1 ? browserWindows(kind) : QList<BrowserWindow>();
    QList<BrowserWindow> result;
    for (const auto &entry : entries) {
        const auto object = entry.toObject();
        BrowserWindow window;
        window.bounds = QRectF(object.value("x").toInt(), object.value("y").toInt(),
                               object.value("width").toInt(), object.value("height").toInt());
        window.title = object.value("title").toString();
        for (const auto &tab : object.value("urls").toArray()) {
            if (const auto url = webAddress(tab.toString()); !url.isEmpty()) {
                window.urls.append(url);
            }
        }
        if (profiles.size() == 1) {
            window.profile = profiles.first();
        } else {
            QSet<QString> candidates;
            for (const auto &previous : stored) {
                if (std::any_of(window.urls.cbegin(), window.urls.cend(),
                                [&previous](const QString &url) { return previous.urls.contains(url); })) {
                    candidates.insert(previous.profile);
                }
            }
            if (candidates.size() == 1) {
                window.profile = *candidates.cbegin();
            }
        }
        if (!window.urls.isEmpty()) {
            result.append(window);
        }
    }
    return result;
}

QJsonObject liveBrowserReply(const QString &path, const QString &kind, int timeout)
{
    constexpr qsizetype limit = 2 * 1024 * 1024;
    QLocalSocket socket;
    socket.setReadBufferSize(limit + 1);
    socket.connectToServer(path, QIODevice::ReadOnly);
    if (!socket.waitForConnected(qMin(timeout, 100))) {
        return {};
    }
    QDeadlineTimer deadline(timeout);
    QByteArray payload;
    do {
        payload.append(socket.read(limit + 1 - payload.size()));
    } while (payload.size() < limit + 1 && !deadline.hasExpired()
             && socket.state() != QLocalSocket::UnconnectedState && socket.waitForReadyRead(deadline.remainingTime()));
    payload.append(socket.read(limit + 1 - payload.size()));
    if (payload.size() > limit) {
        return {};
    }
    const auto reply = QJsonDocument::fromJson(payload).object();
    if (!reply.value("ok").toBool() || reply.value("kind").toString() != kind || !reply.value("windows").isArray())
        return {};
    return reply;
}

QHash<QString, QList<BrowserWindow>> liveBrowserWindows(const QSet<QString> &kinds)
{
    QHash<QString, QList<BrowserWindow>> result;
    const auto runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    const QDir directory(QDir(runtime).filePath(QStringLiteral("prizma-tabs")));
    if (runtime.isEmpty() || !directory.exists()) {
        return result;
    }
    for (const auto &name : directory.entryList({QStringLiteral("*.sock")}, QDir::System | QDir::NoDotAndDotDot)) {
        const auto kind = name.section(u'.', 0, 0);
        if (!kinds.contains(kind))
            continue;
        const auto reply = liveBrowserReply(directory.filePath(name), kind, 1650);
        if (!reply.isEmpty())
            result[kind].append(browserReplyWindows(reply.value("windows").toArray(), kind));
    }
    return result;
}

bool isPrivateBrowserWindow(const QJsonObject &window)
{
    const auto caption = window.value("title").toString();
    return caption.contains(u"private browsing", Qt::CaseInsensitive) || caption.contains(u"incognito", Qt::CaseInsensitive)
        || caption.contains(u"gizli pencere", Qt::CaseInsensitive);
}

int browserMatchScore(const QJsonObject &window, const BrowserWindow &session)
{
    const auto caption = window.value("title").toString();
    const auto frame = window.value("absolute").toObject();
    const QRectF live(frame.value("x").toDouble(), frame.value("y").toDouble(),
                      frame.value("width").toDouble(), frame.value("height").toDouble());
    const bool titleMatches = session.title.size() > 1 && caption.contains(session.title, Qt::CaseInsensitive);
    const bool addressMatches = session.title.isEmpty() && std::any_of(session.urls.cbegin(), session.urls.cend(),
        [&caption](const QString &address) {
            const QUrl url(address);
            const auto page = QFileInfo(url.path()).completeBaseName();
            return (page.size() > 3 && caption.contains(page, Qt::CaseInsensitive))
                || (url.host().size() > 3 && caption.contains(url.host(), Qt::CaseInsensitive));
        });
    const int identity = titleMatches ? 1000 : addressMatches ? 200 : 0;
    if (!session.bounds.isValid() || !live.isValid()) {
        return identity;
    }
    const auto distance = std::abs(session.bounds.x() - live.x()) + std::abs(session.bounds.y() - live.y())
        + std::abs(session.bounds.width() - live.width()) + std::abs(session.bounds.height() - live.height());
    return identity + qMax(0, 96 - qRound(distance));
}

QVariant dbusValue(const QString &service, const QString &path, const QString &interface,
                   const QString &method, const QVariantList &arguments = {})
{
    auto message = QDBusMessage::createMethodCall(service, path, interface, method);
    message.setArguments(arguments);
    const auto answer = QDBusConnection::sessionBus().call(message, QDBus::Block, 300);
    return answer.type() == QDBusMessage::ReplyMessage ? answer.arguments().value(0) : QVariant();
}

QString serviceForPid(const QStringList &services, const QString &prefix, int pid)
{
    const auto suffixed = prefix + u'-' + QString::number(pid);
    if (pid <= 0) {
        return {};
    }
    if (services.contains(suffixed)) {
        return suffixed;
    }
    auto *interface = QDBusConnection::sessionBus().interface();
    if (interface && services.contains(prefix) && interface->servicePid(prefix).value() == quint32(pid)) {
        return prefix;
    }
    return {};
}

QString editorCheckpoint(const QString &service)
{
    const auto data = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    const auto reply = dbusValue(service, QStringLiteral("/MainApplication"),
        QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"),
        {QStringLiteral("org.kde.Kate.Application"), QStringLiteral("activeSession")});
    if (!reply.isValid()) {
        return {};
    }
    const auto session = reply.value<QDBusVariant>().variant().toString();
    return session.isEmpty() ? data + QStringLiteral("/kate/anonymous.katesession")
        : data + QStringLiteral("/kate/sessions/") + QString::fromLatin1(QUrl::toPercentEncoding(session, {}, ".")) + QStringLiteral(".katesession");
}

QStringList editorFiles(const QString &path)
{
    if (path.isEmpty()) {
        return {};
    }
    const KConfig config(path, KConfig::SimpleConfig);
    const auto count = qBound(0, config.group(QStringLiteral("Open Documents")).readEntry("Count", 0), 4096);
    QStringList files;
    for (int i = 0; i < count; ++i) {
        const auto group = config.group(QStringLiteral("Document %1").arg(i));
        const auto url = QUrl(group.readEntry("URL", QString()));
        if (url.isLocalFile() && QFileInfo(url.toLocalFile()).isAbsolute() && QFileInfo(url.toLocalFile()).isFile()) {
            files.append(url.toLocalFile());
        }
    }
    files.removeDuplicates();
    return files;
}

QStringList terminalDirectories(const QString &service)
{
    constexpr auto manager = "org.kde.konsole.Window";
    const auto xml = dbusValue(service, QStringLiteral("/Windows"), QStringLiteral("org.freedesktop.DBus.Introspectable"),
                               QStringLiteral("Introspect")).toString();
    QXmlStreamReader nodes(xml);
    QStringList directories;
    while (!nodes.atEnd()) {
        nodes.readNext();
        if (!nodes.isStartElement() || nodes.name() != u"node") {
            continue;
        }
        bool numeric = false;
        const auto index = nodes.attributes().value("name").toInt(&numeric);
        if (!numeric || index <= 0) {
            continue;
        }
        const auto session = dbusValue(service, QStringLiteral("/Windows/") + QString::number(index),
                                       QString::fromLatin1(manager), QStringLiteral("currentSession")).toInt();
        if (session <= 0) {
            continue;
        }
        const auto pid = dbusValue(service, QStringLiteral("/Sessions/") + QString::number(session),
                                   QStringLiteral("org.kde.konsole.Session"), QStringLiteral("processId")).toInt();
        if (pid > 0) {
            const auto cwd = QFileInfo(QStringLiteral("/proc/%1/cwd").arg(pid)).symLinkTarget();
            if (QFileInfo(cwd).isAbsolute() && QFileInfo(cwd).isDir()) {
                directories.append(cwd);
            }
        }
    }
    return directories;
}

QString directoryForWindow(const QStringList &directories, const QString &caption)
{
    if (directories.size() == 1) {
        return directories.first();
    }
    QStringList matches;
    for (const auto &directory : directories) {
        const auto basename = QFileInfo(directory).fileName();
        if (!basename.isEmpty() && caption.contains(basename, Qt::CaseInsensitive)) {
            matches.append(directory);
        }
    }
    matches.removeDuplicates();
    return matches.size() == 1 ? matches.first() : QString();
}

void attach(QJsonObject &window, const QString &kind, const QStringList &items, const QString &profile = {})
{
    if (!items.isEmpty()) {
        window.insert("content", QJsonObject{{"kind", kind}, {"items", QJsonArray::fromStringList(items)}, {"profile", profile}});
    }
}
WorkspaceCapture captureWorkspace(const QJsonArray &windows, bool awaitCheckpoints)
{
    const auto bus = QDBusConnection::sessionBus();
    const auto services = bus.isConnected() ? bus.interface()->registeredServiceNames().value() : QStringList();
    QSet<QString> kinds;
    QSet<QString> kateServices;
    QSet<QString> konsoleServices;
    QHash<QString, int> browserCounts;
    for (const auto &item : windows) {
        const auto window = item.toObject();
        const auto kind = appKind(window);
        if ((kind == u"firefox" || kind == u"chrome" || kind == u"chromium") && !isPrivateBrowserWindow(window)) {
            kinds.insert(kind);
            ++browserCounts[kind];
        } else if (kind == u"kate") {
            const auto service = serviceForPid(services, QStringLiteral("org.kde.kate"), window.value("pid").toInt());
            if (!service.isEmpty()) {
                kateServices.insert(service);
            }
        } else if (kind == u"konsole") {
            const auto service = serviceForPid(services, QStringLiteral("org.kde.konsole"), window.value("pid").toInt());
            if (!service.isEmpty()) {
                konsoleServices.insert(service);
            }
        }
    }

    struct Checkpoint {
        QString name;
        std::function<QDateTime()> modified;
        QDateTime since;
        QDeadlineTimer deadline;
    };
    QList<Checkpoint> pending;
    QHash<QString, QString> editorPaths;
    WorkspaceCapture capture;
    QHash<QString, QStringList> kdeCache;
    const auto started = QDateTime::currentDateTime();
    const auto live = liveBrowserWindows(kinds);
    auto browserCache = live;
    for (const auto &service : kateServices) {
        const auto files = dbusValue(service, QStringLiteral("/PrizmaDocuments"), QStringLiteral("app.prizma.Kate"), QStringLiteral("files"));
        if (files.isValid()) {
            kdeCache[service] = files.toStringList();
        } else {
            const auto path = editorCheckpoint(service);
            editorPaths.insert(service, path);
            if (!path.isEmpty()) {
                const auto modified = [path] { return QFileInfo(path).lastModified(); };
                pending.append({QStringLiteral("Kate"), modified, started, QDeadlineTimer(5500)});
            }
        }
    }
    for (const auto &service : konsoleServices) {
        kdeCache[service] = terminalDirectories(service);
    }
    for (const auto &kind : kinds) {
        if (!live.contains(kind)) {
            const auto modified = [kind] { return latestBrowserCheckpoint(kind); };
            const auto name = kind == u"firefox" ? QStringLiteral("Firefox")
                : kind == u"chromium" ? QStringLiteral("Chromium") : QStringLiteral("Chrome");
            pending.append({name, modified, started, QDeadlineTimer(kind == u"firefox" ? 16500 : 6500)});
        }
    }
    if (awaitCheckpoints) {
        for (const auto &checkpoint : pending) {
            capture.checkpointSources.append(checkpoint.name);
        }
        capture.checkpointSources.removeDuplicates();
        while (std::any_of(pending.cbegin(), pending.cend(), [](const Checkpoint &checkpoint) {
            return !checkpoint.deadline.hasExpired() && checkpoint.modified() < checkpoint.since;
        })) {
            QThread::msleep(140);
        }
    }

    QHash<QString, QSet<int>> assigned;
    for (const auto &item : windows) {
        auto window = item.toObject();
        const auto kind = appKind(window);
        const auto pid = window.value("pid").toInt();
        if (kinds.contains(kind) && !isPrivateBrowserWindow(window)) {
            if (!browserCache.contains(kind)) {
                browserCache.insert(kind, browserWindows(kind));
            }
            const auto &snapshots = browserCache[kind];
            int best = -1;
            int bestScore = 0;
            bool tied = false;
            for (int index = 0; index < snapshots.size(); ++index) {
                if (assigned.value(kind).contains(index)) {
                    continue;
                }
                const int score = browserMatchScore(window, snapshots.at(index));
                if (score > bestScore) {
                    bestScore = score;
                    best = index;
                    tied = false;
                } else if (score > 0 && score == bestScore) {
                    tied = true;
                }
            }
            if (best < 0 && browserCounts.value(kind) == 1 && snapshots.size() == 1) {
                const bool fresh = live.contains(kind) || (awaitCheckpoints && latestBrowserCheckpoint(kind) >= started);
                if (fresh) {
                    best = 0;
                }
            }
            if (best >= 0 && !tied) {
                const auto &snapshot = snapshots.at(best);
                attach(window, kind, snapshot.urls, snapshot.profile);
                assigned[kind].insert(best);
            }
        } else if (kind == u"kate" || kind == u"konsole") {
            const auto service = serviceForPid(services, QStringLiteral("org.kde.") + kind, pid);
            if (!service.isEmpty()) {
                if (!kdeCache.contains(service)) {
                    kdeCache[service] = editorFiles(editorPaths.value(service));
                }
                const auto contents = kdeCache.value(service);
                if (kind == u"konsole") {
                    const auto directory = directoryForWindow(contents, window.value("title").toString());
                    if (!directory.isEmpty()) {
                        attach(window, kind, {directory});
                    }
                } else {
                    attach(window, kind, contents);
                    kdeCache[service].clear(); // Kate's document list belongs to the instance.
                }
            }
        }
        window.remove("pid");
        window.remove("absolute");
        capture.windows.append(window);
    }
    return capture;
}
}

QJsonArray captureWorkspaceContent(const QJsonArray &windows)
{
    return captureWorkspace(windows, false).windows;
}

WorkspaceCapture captureWorkspaceAtSave(const QJsonArray &windows)
{
    return captureWorkspace(windows, true);
}

QString workspaceContentSummary(const QJsonArray &windows)
{
    int tabs = 0, files = 0, directories = 0;
    for (const auto &entry : windows) {
        const auto content = entry.toObject().value("content").toObject();
        const auto kind = content.value("kind").toString();
        const auto count = content.value("items").toArray().size();
        if (kind == u"kate") files += count;
        else if (kind == u"konsole") directories += count;
        else tabs += count;
    }
    QStringList result;
    if (tabs) result.append(QObject::tr("%1 sekme").arg(tabs));
    if (files) result.append(QObject::tr("%1 dosya").arg(files));
    if (directories) result.append(QObject::tr("%1 terminal klasörü").arg(directories));
    return result.join(QStringLiteral(" · "));
}

QJsonObject launchWorkspaceWindow(const QJsonObject &window)
{
    const auto content = window.value("content").toObject();
    const auto kind = appKind(window);
    if (content.isEmpty() || kind.isEmpty() || content.value("kind").toString() != kind) {
        return {};
    }
    const auto saved = content.value("items").toArray();
    QStringList items;
    for (const auto &item : saved) {
        const auto value = item.toString();
        if (kind == u"kate" || kind == u"konsole") {
            const QFileInfo info(value);
            if (info.isAbsolute() && (kind == u"kate" ? info.isFile() : info.isDir())) {
                items.append(info.absoluteFilePath());
            }
        } else if (const auto address = webAddress(value); !address.isEmpty()) {
            items.append(address);
        }
    }
    if (items.isEmpty()) {
        return {{"started", false}, {"missingContent", saved.size()}};
    }

    QString program = kind;
    QStringList arguments;
    const auto profile = content.value("profile").toString();
    if (kind == u"konsole") {
        arguments = {QStringLiteral("--separate"), QStringLiteral("--workdir"), items.first()};
    } else if (kind == u"kate") {
        arguments = QStringList{QStringLiteral("--startanon"), QStringLiteral("--")} + items;
    } else if (kind == u"firefox") {
        if (!profile.isEmpty() && firefoxProfiles().contains(profile)) {
            arguments = {QStringLiteral("--profile"), profile};
        } else if (!profile.isEmpty()) {
            return {{"started", false}, {"missingContent", saved.size()}};
        }
        if (items.size() == 1) {
            arguments.append(QStringLiteral("--new-window"));
        }
        arguments.append(items);
    } else {
        if (kind == u"chrome") {
            program = QStandardPaths::findExecutable(QStringLiteral("google-chrome-stable")).isEmpty()
                ? QStringLiteral("google-chrome") : QStringLiteral("google-chrome-stable");
        }
        if (!profile.isEmpty()) {
            if (profile.contains(u'/') || (profile != u"Default" && !profile.startsWith(u"Profile "))
                || !chromiumData(kind).exists(profile)) {
                return {{"started", false}, {"missingContent", saved.size()}};
            }
            arguments.append(QStringLiteral("--profile-directory=") + profile);
        }
        arguments.append(QStringLiteral("--new-window"));
        arguments.append(items);
    }
    const auto executable = QStandardPaths::findExecutable(program);
    QProcess process;
    process.setProgram(executable);
    process.setArguments(arguments);
    if (kind == u"kate") {
        const auto root = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
            + QStringLiteral("/prizma/qt-plugins");
        if (QFileInfo::exists(root + QStringLiteral("/kf6/ktexteditor/prizma_kate.so"))) {
            auto environment = QProcessEnvironment::systemEnvironment();
            const auto existing = environment.value(QStringLiteral("QT_PLUGIN_PATH"));
            environment.insert(QStringLiteral("QT_PLUGIN_PATH"), existing.isEmpty() ? root : root + u':' + existing);
            process.setProcessEnvironment(environment);
        }
    }
    const bool started = !executable.isEmpty() && process.startDetached();
    return {{"started", started}, {"missingContent", started ? saved.size() - items.size() : saved.size()}};
}

static QVariantMap probePublicTabs(const QStringList &checkpointUrls, QHash<QString, QSet<QString>> *byBrowser,
                                   QSet<QString> *respondingBrowsers)
{
    QSet<QString> wanted;
    for (const auto &value : checkpointUrls) {
        if (value.size() <= 4096) {
            const auto address = webAddress(value);
            if (!address.isEmpty())
                wanted.insert(address);
        }
        if (wanted.size() >= 256)
            break;
    }
    if (wanted.isEmpty())
        return {{"state", "no-profile"}};
    const QStringList kinds{QStringLiteral("chrome"), QStringLiteral("chromium"), QStringLiteral("firefox")};
    struct Endpoints { QStringList names; int replied = 0; int failed = 0; int untested = 0; };
    QHash<QString, Endpoints> endpoints;
    const auto runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    const QDir directory(QDir(runtime).filePath(QStringLiteral("prizma-tabs")));
    int rounds = 0;
    if (!runtime.isEmpty() && directory.exists()) {
        for (const auto &name : directory.entryList({QStringLiteral("*.sock")}, QDir::System | QDir::NoDotAndDotDot)) {
            const auto kind = name.section(u'.', 0, 0);
            if (!kinds.contains(kind))
                continue;
            auto &entry = endpoints[kind];
            if (entry.names.size() < 4) {
                entry.names.append(name);
                rounds = qMax(rounds, int(entry.names.size()));
            } else {
                ++entry.untested;
            }
        }
    }

    QSet<QString> matches;
    QSet<QString> hosts;
    const QDeadlineTimer budget(3800);
    for (int index = 0; index < rounds; ++index) {
        // Give each browser one chance before checking any second profile.
        for (const auto &kind : kinds) {
            auto &entry = endpoints[kind];
            if (index >= entry.names.size())
                continue;
            if (budget.remainingTime() <= 100) {
                ++entry.untested;
                continue;
            }
            const auto reply = liveBrowserReply(directory.filePath(entry.names.at(index)), kind,
                                                 int(qMin<qint64>(budget.remainingTime() - 100, 1600)));
            if (reply.isEmpty()) {
                ++entry.failed;
                continue;
            }
            ++entry.replied;
            if (respondingBrowsers)
                respondingBrowsers->insert(kind);
            for (const auto &item : reply.value("windows").toArray()) {
                const auto window = item.toObject();
                if (window.value("incognito").toBool())
                    continue;
                for (const auto &tab : window.value("urls").toArray()) {
                    const auto value = tab.toString();
                    if (value.size() > 4096)
                        continue;
                    const auto url = webAddress(value);
                    if (!wanted.contains(url))
                        continue;
                    matches.insert(url);
                    if (byBrowser)
                        (*byBrowser)[kind].insert(url);
                    hosts.insert(QUrl(url).host(QUrl::EncodeUnicode));
                }
            }
        }
    }

    QVariantMap browsers;
    bool responded = false;
    bool partial = false;
    for (const auto &kind : kinds) {
        const auto entry = endpoints.value(kind);
        responded |= entry.replied > 0;
        partial |= entry.failed > 0 || entry.untested > 0;
        const auto status = entry.replied ? (entry.failed || entry.untested ? "partial" : "replied")
            : entry.failed ? "no-reply" : entry.untested ? "not-checked" : "no-endpoint";
        browsers.insert(kind, QString::fromLatin1(status));
    }
    if (!responded)
        return {{"state", "unavailable"}, {"browsers", browsers}};
    QStringList labels = hosts.values();
    labels.sort();
    return {{"state", partial ? "partial" : "ready"}, {"count", matches.size()}, {"hosts", labels.mid(0, 3)}, {"browsers", browsers}};
}


QVariantMap liveProjectTabSummary(const QStringList &checkpointUrls)
{
    return probePublicTabs(checkpointUrls, nullptr, nullptr);
}

BrowserRestorePlan makeBrowserRestorePlan(const QJsonArray &windows, const QHash<QString, QSet<QString>> &alreadyOpen,
                                         const QSet<QString> &responded, const QHash<QString, QString> &soleProfile)
{
    BrowserRestorePlan plan;
    QHash<QString, QSet<QString>> seenByDestination;
    for (const auto &value : windows) {
        const auto window = value.toObject();
        const auto content = window.value("content").toObject();
        const auto kind = appKind(window);
        if ((kind != u"chrome" && kind != u"chromium" && kind != u"firefox") || content.value("kind").toString() != kind)
            continue;
        const auto profile = content.value("profile").toString();
        const auto destination = kind + u'\n' + profile;
        const bool checked = responded.contains(kind) && (profile.isEmpty() || soleProfile.value(kind) == profile);
        auto &seen = seenByDestination[destination];
        const auto index = int(plan.windows.size());
        plan.windows.append(window);
        for (const auto &item : content.value("items").toArray()) {
            if (item.toString().size() > 4096)
                continue;
            const auto url = webAddress(item.toString());
            if (url.isEmpty() || seen.contains(url))
                continue;
            seen.insert(url);
            const auto address = QUrl(url);
            const auto label = address.toDisplayString(QUrl::RemoveQuery | QUrl::RemoveFragment);
            const auto open = alreadyOpen.value(kind).contains(url);
            const QString state = open ? QStringLiteral("open")
                : checked ? QStringLiteral("new") : QStringLiteral("unknown");
            plan.rows.append(QVariantMap{{"label", label}, {"browser", kind}, {"state", state}});
            plan.targets.append({index, url});
            if (plan.rows.size() >= 256)
                return plan;
        }
    }
    return plan;
}

BrowserRestorePlan probeBrowserRestorePlan(const QJsonArray &windows)
{
    const auto candidate = makeBrowserRestorePlan(windows, {}, {});
    QStringList wanted;
    for (const auto &target : candidate.targets)
        wanted.append(target.second);
    QHash<QString, QSet<QString>> open;
    QSet<QString> responded;
    probePublicTabs(wanted, &open, &responded);
    QHash<QString, QString> soleProfile;
    for (const auto &kind : responded) {
        const auto profiles = kind == u"firefox" ? firefoxProfiles() : chromiumProfiles(kind);
        if (profiles.size() == 1)
            soleProfile.insert(kind, profiles.first());
    }
    return makeBrowserRestorePlan(windows, open, responded, soleProfile);
}

QJsonArray selectedBrowserRestoreWindows(const BrowserRestorePlan &plan, const QVariantList &selected,
                                         const BrowserRestorePlan *refreshed)
{
    QSet<int> picks;
    for (const auto &value : selected) {
        bool ok = false;
        const int index = value.toString().toInt(&ok);
        if (!ok || index < 0 || index >= plan.targets.size())
            continue;
        const auto state = plan.rows.at(index).toMap().value("state").toString();
        if (state == u"open")
            continue;
        if (refreshed) {
            if (plan.targets != refreshed->targets)
                return {};
            const auto now = refreshed->rows.at(index).toMap().value("state").toString();
            if (now == u"open" || (state == u"new" && now == u"unknown"))
                continue;
        }
        picks.insert(index);
    }
    QHash<int, QJsonArray> byWindow;
    for (int i = 0; i < plan.targets.size(); ++i) {
        if (picks.contains(i))
            byWindow[plan.targets[i].first].append(plan.targets[i].second);
    }
    QJsonArray result;
    for (int i = 0; i < plan.windows.size(); ++i) {
        if (!byWindow.contains(i))
            continue;
        auto window = plan.windows.at(i).toObject();
        auto content = window.value("content").toObject();
        content.insert("items", byWindow.value(i));
        window.insert("content", content);
        result.append(window);
    }
    return result;
}
