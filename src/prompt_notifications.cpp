#include "prompt_notifications.h"
#include "agent_status_feed.h"
#include <QSettings>

#include "layout_profiles.h"
#include "session_origin.h"
#include "token_usage.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <QXmlStreamReader>

#include <algorithm>

namespace {
const auto notifications = QStringLiteral("org.freedesktop.Notifications");
const auto notificationPath = QStringLiteral("/org/freedesktop/Notifications");
const auto uuidPattern = QRegularExpression(QStringLiteral("^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$"));
const auto servicePattern = QRegularExpression(QStringLiteral("^:[0-9]+\\.[0-9]+$"));
const auto tabPattern = QRegularExpression(QStringLiteral("^/Sessions/([0-9]+)$"));
const auto konsoleWindow = QStringLiteral("org.kde.konsole.Window");
constexpr qint64 minute = 60 * 1000;
constexpr qint64 day = 24 * 60 * minute;
constexpr int maxHistory = 200;
constexpr int maxRoutes = 300;

QString sessionKey(const QString &provider, const QString &session)
{
    return provider + u':' + session;
}

QString sourceFor(const QString &provider)
{
    if (provider == u"codex")
        return QStringLiteral("Codex");
    if (provider == u"claude")
        return QStringLiteral("Claude Code");
    if (provider == u"gemini")
        return QStringLiteral("Gemini CLI");
    return {};
}

QString providerFor(const QString &source)
{
    if (source == u"Codex")
        return QStringLiteral("codex");
    if (source == u"Claude Code")
        return QStringLiteral("claude");
    if (source == u"Gemini CLI")
        return QStringLiteral("gemini");
    return {};
}

int activityPriority(const QVariantMap &activity)
{
    if (activity.value("phase").toString() == u"approval" || activity.value("phase").toString() == u"question")
        return 3;
    if (activity.value("active").toBool())
        return 2;
    return activity.value("phase").toString() == u"finished" ? 1 : 0;
}
}

PromptNotifications::Destination PromptNotifications::Destination::fromJson(const QJsonObject &object)
{
    return {object.value("provider").toString(), object.value("session").toString(),
        object.value("cwd").toString(), object.value("service").toString(), object.value("tab").toString(),
        object.value("at").toInteger()};
}

QJsonObject PromptNotifications::Destination::toJson() const
{
    return {{"provider", provider}, {"session", session}, {"cwd", cwd}, {"service", service}, {"tab", tab}, {"at", at}};
}

bool PromptNotifications::Destination::valid() const
{
    return !sourceFor(provider).isEmpty() && uuidPattern.match(session).hasMatch();
}

bool PromptNotifications::Destination::hasTerminal() const
{
    return servicePattern.match(service).hasMatch() && tabPattern.match(tab).hasMatch();
}

PromptNotifications::PromptNotifications(TokenUsage &tokens, LayoutProfiles &layouts, bool enabled, bool agentFeedBlocked)
    : m_layouts(layouts), m_agentBlocked(agentFeedBlocked), m_started(QDateTime::currentMSecsSinceEpoch())
{
    if (!enabled)
        return;
    m_enabled = true;
    const auto path = QSettings().value("panel/agentStatusFile").toString();
    if (AgentStatusFeed::validPath(path)) m_agentFeedPath = path;

    auto bus = QDBusConnection::sessionBus();
    if (bus.isConnected()) {
        const auto busService = QStringLiteral("org.freedesktop.DBus");
        const auto message = QDBusMessage::createMethodCall(busService, QStringLiteral("/org/freedesktop/DBus"),
            busService, QStringLiteral("GetId"));
        const QDBusReply<QString> reply = bus.call(message, QDBus::Block, 350);
        if (reply.isValid())
            m_busId = reply.value();
        bus.connect(notifications, notificationPath, notifications, QStringLiteral("ActionInvoked"),
                    this, SLOT(openAction(uint,QString)));
        bus.connect(notifications, notificationPath, notifications, QStringLiteral("NotificationClosed"),
                    this, SLOT(closed(uint,uint)));
        auto *watcher = new QDBusServiceWatcher(notifications, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
        connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this, [this] { m_notices.clear(); });
    }

    const auto data = QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);
    if (!data.isEmpty())
        m_historyPath = QDir(data).filePath(QStringLiteral("prompt-notifications.json"));
    loadHistory();
    connect(&tokens, &TokenUsage::activityChanged, this, [this, &tokens] {
        m_scannedActivities = tokens.activities();
        checkFinished(m_scannedActivities);
        refreshActivities(QDateTime::currentMSecsSinceEpoch());
        saveHistory();
    });

    const auto runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    if (!runtime.isEmpty() && QDir::isAbsolutePath(runtime))
        m_eventDirectory = QDir(runtime).filePath(QStringLiteral("prizma-llm-events"));
    auto *timer = new QTimer(this);
    connect(timer, &QTimer::timeout, this, &PromptNotifications::readEvents);
    timer->start(900);
    m_agentTimer = new QTimer(this);
    m_agentTimer->setObjectName(QStringLiteral("agentFeedPoll"));
    m_agentTimer->setInterval(5000);
    connect(m_agentTimer, &QTimer::timeout, this, [this] { readAgentFeed(QDateTime::currentMSecsSinceEpoch()); });
    if (!m_agentFeedPath.isEmpty()) {
        readAgentFeed(QDateTime::currentMSecsSinceEpoch());
        if (!m_agentBlocked) m_agentTimer->start();
    }
    readEvents();
}

bool PromptNotifications::chooseAgentFeed(const QUrl &url)
{
    if (!m_enabled || m_agentBlocked || !url.isLocalFile() || !url.host().isEmpty() || !AgentStatusFeed::validPath(url.toLocalFile())
        || !QFileInfo(url.toLocalFile()).isFile()) return false;
    m_agentFeedPath = url.toLocalFile();
    QSettings().setValue("panel/agentStatusFile", m_agentFeedPath);
    readAgentFeed(QDateTime::currentMSecsSinceEpoch());
    m_agentTimer->start();
    Q_EMIT agentFeedChanged();
    return true;
}

void PromptNotifications::removeAgentFeed()
{
    if (!m_enabled) return;
    m_agentTimer->stop();
    m_agentFeedPath.clear();
    QSettings().remove("panel/agentStatusFile");
    readAgentFeed(QDateTime::currentMSecsSinceEpoch());
    Q_EMIT agentFeedChanged();
}

void PromptNotifications::setAgentFeedBlocked(bool blocked)
{
    if (m_agentBlocked == blocked) return;
    m_agentBlocked = blocked;
    if (!m_enabled || !m_agentTimer) return;
    if (blocked) m_agentTimer->stop();
    readAgentFeed(QDateTime::currentMSecsSinceEpoch());
    if (!blocked && !m_agentFeedPath.isEmpty()) m_agentTimer->start();
}

void PromptNotifications::readAgentFeed(qint64 now)
{
    const auto result = m_agentFeedPath.isEmpty() ? AgentStatusFeed::Result{{}, "disabled"}
        : m_agentBlocked ? AgentStatusFeed::Result{{}, "blocked"} : AgentStatusFeed::readLocal(m_agentFeedPath, now);
    if (m_agentStatus != result.status) { m_agentStatus = result.status; Q_EMIT agentFeedChanged(); }
    if (m_agentRows != result.rows) { m_agentRows = result.rows; refreshActivities(now); }
}

void PromptNotifications::readEvents()
{
    const auto now = QDateTime::currentMSecsSinceEpoch();
    m_completedTurns.removeIf([now](auto entry) { return entry.value() < now - 10 * minute; });
    m_lastFinished.removeIf([now](auto entry) { return entry.value() < now - day; });
    m_notices.removeIf([now](auto entry) { return entry.value().expires < now; });

    const QFileInfo directory(m_eventDirectory);
    if (!m_eventDirectory.isEmpty() && directory.isDir() && !directory.isSymLink()) {
        const QDir queue(m_eventDirectory);
        const auto files = queue.entryInfoList({QStringLiteral("*.json")},
            QDir::Files | QDir::Readable | QDir::NoSymLinks, QDir::Time | QDir::Reversed);
        for (const auto &info : files) {
            QFile file(info.absoluteFilePath());
            const auto event = file.open(QIODevice::ReadOnly) && file.size() <= 8192
                ? QJsonDocument::fromJson(file.readAll()).object() : QJsonObject{};
            file.close();
            if (!file.remove())
                continue;
            const auto destination = Destination::fromJson(event);
            if (!destination.valid() || destination.at > now + minute || destination.at < now - day)
                continue;

            const auto key = sessionKey(destination.provider, destination.session);
            if (destination.hasTerminal() && destination.at >= m_routes.value(key).at) {
                m_routes.insert(key, destination);
                if (m_routes.size() > maxRoutes) {
                    const auto oldest = std::min_element(m_routes.begin(), m_routes.end(),
                        [](const Destination &a, const Destination &b) { return a.at < b.at; });
                    m_routes.erase(oldest);
                }
                m_dirty = true;
            }
            const auto kind = event.value("kind").toString();
            const bool approval = kind == u"approval";
            if (!approval && (kind != u"finished" || destination.provider != u"gemini"))
                continue;
            const bool obsolete = destination.at <= m_lastFinished.value(key);
            if (!approval)
                m_lastFinished.insert(key, qMax(destination.at, m_lastFinished.value(key)));
            const auto id = QStringLiteral("hook:") + info.completeBaseName();
            const bool popup = !obsolete && destination.at >= now - 2 * minute;
            record(destination, id, approval, popup);
            const auto previous = m_hookActivities.value(key);
            if ((!approval || !obsolete) && destination.at >= previous.destination.at)
                m_hookActivities.insert(key, {destination, id, approval});
        }
    }
    refreshActivities(now);
    saveHistory();
}

void PromptNotifications::checkFinished(const QVariantList &activities)
{
    for (const auto &value : activities) {
        const auto activity = value.toMap();
        if (activity.value("phase").toString() != u"finished")
            continue;
        const auto at = activity.value("updated").toLongLong();
        const Destination destination{providerFor(activity.value("source").toString()),
            activity.value("session").toString().toLower(), activity.value("cwd").toString(), {}, {}, at};
        if (!destination.valid() || destination.provider == u"gemini")
            continue;
        const auto key = sessionKey(destination.provider, destination.session);
        m_lastFinished.insert(key, qMax(at, m_lastFinished.value(key)));
        const auto started = activity.value("started").toLongLong();
        const auto turn = QStringLiteral("turn:") + key + u':' + QString::number(started ? started : at);
        if (m_completedTurns.contains(turn))
            continue;
        m_completedTurns.insert(turn, at);
        record(destination, turn, false, at >= m_started);
    }
}

void PromptNotifications::refreshActivities(qint64 now)
{
    m_hookActivities.removeIf([now](auto entry) {
        const auto notice = entry.value();
        return notice.destination.at < now - (notice.approval ? 15 : 5) * minute;
    });

    QHash<QString, QVariantMap> sessions;
    QVariantList activities;
    for (const auto &value : std::as_const(m_scannedActivities)) {
        const auto activity = value.toMap();
        const auto session = activity.value("session").toString().toLower();
        if (session.isEmpty()) {
            activities.append(activity);
            continue;
        }
        const auto key = sessionKey(providerFor(activity.value("source").toString()), session);
        if (!sessions.contains(key) || activity.value("updated").toLongLong() > sessions.value(key).value("updated").toLongLong())
            sessions.insert(key, activity);
    }

    for (auto it = m_hookActivities.cbegin(); it != m_hookActivities.cend(); ++it) {
        const auto &event = it.value();
        const auto &destination = event.destination;
        auto &activity = sessions[it.key()];
        const auto started = activity.value("started").toLongLong();
        const auto updated = activity.value("updated").toLongLong();
        if (started > destination.at || (updated >= destination.at && !activity.value("active").toBool())
            || (event.approval && updated > destination.at + 1000))
            continue;
        activity.insert("source", sourceFor(destination.provider));
        activity.insert("session", destination.session);
        if (activity.value("cwd").toString().isEmpty())
            activity.insert("cwd", destination.cwd);
        if (activity.value("project").toString().isEmpty())
            activity.insert("project", QFileInfo(destination.cwd).fileName());
        activity.insert("active", event.approval);
        activity.insert("phase", event.approval ? QStringLiteral("approval") : QStringLiteral("finished"));
        activity.insert("started", started ? started : destination.at);
        activity.insert("updated", qMax(updated, destination.at));
    }
    for (const auto &activity : std::as_const(sessions))
        activities.append(activity);
    for (const auto &value : std::as_const(m_agentRows))
        if (value.toMap().value("updated").toLongLong() > now - AgentStatusFeed::maxAge) activities.append(value);
    std::stable_sort(activities.begin(), activities.end(), [](const QVariant &left, const QVariant &right) {
        const auto a = left.toMap();
        const auto b = right.toMap();
        const auto priority = activityPriority(a) - activityPriority(b);
        if (priority)
            return priority > 0;
        const auto aUpdated = a.value("updated").toLongLong();
        const auto bUpdated = b.value("updated").toLongLong();
        if (aUpdated != bUpdated)
            return aUpdated > bUpdated;
        return a.value("session").toString() < b.value("session").toString();
    });
    if (activities != m_activities) {
        m_activities = activities;
        Q_EMIT activitiesChanged();
    }
}

QVariantList PromptNotifications::history() const
{
    QVariantList rows;
    for (const auto &notice : m_history) {
        const auto &destination = notice.destination;
        rows.append(QVariantMap{{"id", notice.id}, {"source", sourceFor(destination.provider)},
            {"session", destination.session}, {"project", QFileInfo(destination.cwd).fileName()},
            {"cwd", destination.cwd}, {"at", destination.at}, {"approval", notice.approval}});
    }
    return rows;
}

void PromptNotifications::loadHistory()
{
    QFile file(m_historyPath);
    if (!file.open(QIODevice::ReadOnly) || file.size() > 2 * 1024 * 1024)
        return;
    const auto object = QJsonDocument::fromJson(file.readAll()).object();
    if (object.value("version").toInt() != 1)
        return;
    const bool currentBus = !m_busId.isEmpty() && object.value("bus").toString() == m_busId;
    if (currentBus) {
        const auto routes = object.value("routes").toArray();
        for (const auto &entry : routes) {
            const auto destination = Destination::fromJson(entry.toObject());
            if (destination.valid() && destination.hasTerminal())
                m_routes.insert(sessionKey(destination.provider, destination.session), destination);
            if (m_routes.size() >= maxRoutes)
                break;
        }
    }
    const auto history = object.value("history").toArray();
    for (const auto &entry : history) {
        const auto row = entry.toObject();
        auto destination = Destination::fromJson(row);
        const auto id = row.value("id").toString();
        if (!destination.valid() || id.isEmpty() || destination.at <= 0)
            continue;
        if (!currentBus) {
            destination.service.clear();
            destination.tab.clear();
        }
        const bool approval = row.value("approval").toBool();
        m_history.append({destination, id, approval});
        const auto key = sessionKey(destination.provider, destination.session);
        if (!approval)
            m_lastFinished.insert(key, qMax(destination.at, m_lastFinished.value(key)));
        if (id.startsWith(u"hook:") && !m_hookActivities.contains(key)
            && destination.at > m_started - (approval ? 15 : 5) * minute)
            m_hookActivities.insert(key, m_history.constLast());
        if (m_history.size() >= maxHistory)
            break;
    }
}

void PromptNotifications::saveHistory()
{
    if (!m_dirty || m_historyPath.isEmpty() || !QDir().mkpath(QFileInfo(m_historyPath).absolutePath()))
        return;
    QJsonArray history;
    for (const auto &notice : std::as_const(m_history)) {
        auto row = notice.destination.toJson();
        row.insert("id", notice.id);
        row.insert("approval", notice.approval);
        history.append(row);
    }
    QJsonArray routes;
    for (const auto &destination : std::as_const(m_routes))
        routes.append(destination.toJson());
    const auto contents = QJsonDocument(QJsonObject{{"version", 1}, {"bus", m_busId},
        {"routes", routes}, {"history", history}}).toJson(QJsonDocument::Compact);
    QSaveFile file(m_historyPath);
    if (file.open(QIODevice::WriteOnly) && file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner)
        && file.write(contents) == contents.size() && file.commit())
        m_dirty = false;
}

void PromptNotifications::setCompletionPopups(bool value)
{
    if (m_focusPolicy.completionPopups == value)
        return;
    m_focusPolicy.completionPopups = value;
    Q_EMIT focusPolicyChanged();
}

void PromptNotifications::setFocusQuiet(bool value)
{
    if (m_focusPolicy.quiet == value)
        return;
    m_focusPolicy.quiet = value;
    Q_EMIT focusPolicyChanged();
}

void PromptNotifications::setFocusAllowApprovals(bool value)
{
    if (m_focusPolicy.focusAllowApprovals == value)
        return;
    m_focusPolicy.focusAllowApprovals = value;
    Q_EMIT focusPolicyChanged();
}

void PromptNotifications::setFocusAllowCompletions(bool value)
{
    if (m_focusPolicy.focusAllowCompletions == value)
        return;
    m_focusPolicy.focusAllowCompletions = value;
    Q_EMIT focusPolicyChanged();
}

void PromptNotifications::record(const Destination &destination, const QString &id, bool approval, bool popup)
{
    if (std::any_of(m_history.cbegin(), m_history.cend(), [&id](const Notice &notice) { return notice.id == id; }))
        return;
    const Notice notice{destination, id, approval, QDateTime::currentMSecsSinceEpoch() + day};
    m_focusPolicy.dispatch(approval, popup, [this, &destination, &notice] {
        const auto position = std::find_if(m_history.cbegin(), m_history.cend(),
            [&destination](const Notice &other) { return other.destination.at <= destination.at; });
        m_history.insert(position, notice);
        if (m_history.size() > maxHistory)
            m_history.removeLast();
        m_dirty = true;
        Q_EMIT historyChanged();
    }, [this, &notice] { notify(notice); });
}

void PromptNotifications::notify(const Notice &notice)
{
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    const auto &destination = notice.destination;
    const auto approval = notice.approval;
    const auto provider = sourceFor(destination.provider);
    const auto title = approval ? tr("%1 onay bekliyor").arg(provider) : tr("%1 yanıtı tamamladı").arg(provider);
    const auto action = tr("Oturuma git");
    const auto name = QFileInfo(destination.cwd).fileName().left(100).toHtmlEscaped();
    const auto body = name.isEmpty() ? action : name;
    QVariantMap hints{{QStringLiteral("urgency"), QVariant::fromValue(uchar(approval ? 2 : 1))},
                      {QStringLiteral("x-prizma-prompt"), true}};
    uint previous = 0;
    for (auto it = m_notices.cbegin(); it != m_notices.cend(); ++it) {
        if (it->approval && it->destination.provider == destination.provider
            && it->destination.session == destination.session) {
            previous = it.key();
            break;
        }
    }
    auto message = QDBusMessage::createMethodCall(notifications, notificationPath, notifications, QStringLiteral("Notify"));
    message << QStringLiteral("Prizma") << previous << QStringLiteral("dialog-information") << title << body
            << QStringList{QStringLiteral("default"), action, QStringLiteral("open"), action}
            << hints << (approval ? 0 : -1);

    auto *watch = new QDBusPendingCallWatcher(bus.asyncCall(message, 3000), this);
    connect(watch, &QDBusPendingCallWatcher::finished, this, [this, notice, previous](QDBusPendingCallWatcher *call) {
        const QDBusPendingReply<uint> result = *call;
        call->deleteLater();
        if (!result.isError()) {
            if (previous)
                m_notices.remove(previous);
            m_notices.insert(result.value(), notice);
        }
    });
}

void PromptNotifications::openAction(uint id, const QString &action)
{
    if ((action != u"default" && action != u"open") || !m_notices.contains(id))
        return;
    open(m_notices.take(id).destination);
}

bool PromptNotifications::openSession(const QString &source, const QString &session, const QString &cwd)
{
    return open({providerFor(source), session.toLower(), cwd, {}, {}, 0});
}

bool PromptNotifications::openHistory(const QString &id)
{
    const auto found = std::find_if(m_history.cbegin(), m_history.cend(),
        [&id](const Notice &notice) { return notice.id == id; });
    return found != m_history.cend() && open(found->destination);
}

bool PromptNotifications::open(const Destination &destination)
{
    if (!destination.valid())
        return false;
    const auto key = sessionKey(destination.provider, destination.session);
    auto route = m_routes.value(key, destination);
    if (route.cwd.isEmpty())
        route.cwd = destination.cwd;
    return openOwner(route) || focusKonsole(route) || reopen(route);
}

// Return to the application the session is running in before considering a terminal.
bool PromptNotifications::openOwner(const Destination &destination)
{
    const auto home = [](const char *variable, const QString &directory) {
        const auto value = qEnvironmentVariable(variable);
        return QDir(value.isEmpty() ? QDir::home().filePath(directory) : value);
    };
    QString origin;
    if (destination.provider == u"claude")
        origin = claudeSessionOrigin(home("CLAUDE_CONFIG_DIR", QStringLiteral(".claude")).filePath(QStringLiteral("projects")),
                                     destination.session);
    else if (destination.provider == u"codex")
        origin = codexSessionOrigin(home("CODEX_HOME", QStringLiteral(".codex")).filePath(QStringLiteral("sessions")),
                                    destination.session);

    if (isT3Origin(origin)) {
        const auto data = home("T3CODE_HOME", QStringLiteral(".t3")).filePath(QStringLiteral("userdata"));
        const auto thread = t3ThreadUrl(data, destination.provider, destination.session);
        const QStringList windows{QStringLiteral("com.t3tools.t3code"), QStringLiteral("t3code")};
        const bool opened = !thread.isEmpty() && QDesktopServices::openUrl(thread);
        // Without a known thread, the application itself is still the right place to land.
        if (!opened && !m_layouts.canFocusApplication(windows))
            return false;
        m_layouts.focusApplication(windows);
        // The link reaches T3 Code through a second process, which can settle after the first raise.
        if (opened)
            QTimer::singleShot(700, &m_layouts, [this, windows] { m_layouts.focusApplication(windows); });
        return true;
    }
    if (origin == u"claude-desktop") {
        const QStringList windows{QStringLiteral("com.anthropic.claude"), QStringLiteral("claude-desktop")};
        if (!m_layouts.canFocusApplication(windows))
            return false;
        m_layouts.focusApplication(windows);
        return true;
    }
    if (origin == u"claude-vscode")
        return QDesktopServices::openUrl(QUrl(QStringLiteral("vscode://anthropic.claude-code/open?session=") + destination.session));
    return false;
}

void PromptNotifications::closed(uint id, uint reason)
{
    // Plasma can retain expired popups in its notification history.
    if (reason != 1)
        m_notices.remove(id);
}

bool PromptNotifications::focusKonsole(const Destination &destination)
{
    if (!destination.hasTerminal())
        return false;
    const auto tab = tabPattern.match(destination.tab);

    auto bus = QDBusConnection::sessionBus();
    auto introspect = QDBusMessage::createMethodCall(destination.service, QStringLiteral("/Windows"),
        QStringLiteral("org.freedesktop.DBus.Introspectable"), QStringLiteral("Introspect"));
    const QDBusReply<QString> xmlReply = bus.call(introspect, QDBus::Block, 350);
    if (!xmlReply.isValid())
        return false;
    const auto pid = bus.interface()->servicePid(destination.service);
    if (!pid.isValid())
        return false;
    const int session = tab.captured(1).toInt();
    const QRegularExpression numeric(QStringLiteral("^[0-9]+$"));
    QXmlStreamReader xml(xmlReply.value());
    while (!xml.atEnd()) {
        xml.readNext();
        if (!xml.isStartElement() || xml.name() != u"node")
            continue;
        const auto node = xml.attributes().value(u"name").toString();
        if (!numeric.match(node).hasMatch())
            continue;
        const auto path = QStringLiteral("/Windows/") + node;
        auto query = QDBusMessage::createMethodCall(destination.service, path, konsoleWindow, QStringLiteral("sessionList"));
        const QDBusReply<QStringList> tabs = bus.call(query, QDBus::Block, 350);
        if (!tabs.isValid() || !tabs.value().contains(QString::number(session)))
            continue;
        auto select = QDBusMessage::createMethodCall(destination.service, path, konsoleWindow,
            QStringLiteral("setCurrentSession"));
        select << session;
        const auto selected = bus.call(select, QDBus::Block, 350);
        if (selected.type() == QDBusMessage::ErrorMessage)
            return false;
        auto titleQuery = QDBusMessage::createMethodCall(destination.service, destination.tab,
            QStringLiteral("org.kde.konsole.Session"), QStringLiteral("title"));
        titleQuery << 1;
        const QDBusReply<QString> title = bus.call(titleQuery, QDBus::Block, 350);
        // The requested live tab was selected. A busy compositor or ambiguous
        // window title must not start a duplicate resume in a second terminal.
        m_layouts.focusKonsole(pid.value(), title.value());
        return true;
    }
    return false;
}

bool PromptNotifications::reopen(const Destination &destination)
{
    if (destination.provider == u"codex"
        && QDesktopServices::openUrl(QUrl(QStringLiteral("codex://threads/") + destination.session)))
        return true;

    const bool codex = destination.provider == u"codex";
    auto program = QStandardPaths::findExecutable(destination.provider);
    if (program.isEmpty() && destination.provider == u"gemini") {
        const auto home = QDir::home();
        program = QStandardPaths::findExecutable(destination.provider,
            {home.filePath(QStringLiteral(".local/npm-global/bin")), home.filePath(QStringLiteral(".local/bin"))});
    }
    const auto terminal = QStandardPaths::findExecutable(QStringLiteral("konsole"));
    if (program.isEmpty() || terminal.isEmpty())
        return false;
    QStringList args;
    if (QDir::isAbsolutePath(destination.cwd) && QFileInfo(destination.cwd).isDir())
        args << QStringLiteral("--workdir") << destination.cwd;
    args << QStringLiteral("-e") << program << (codex ? QStringLiteral("resume") : QStringLiteral("--resume"))
         << destination.session;
    return QProcess::startDetached(terminal, args);
}
