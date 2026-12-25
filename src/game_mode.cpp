#include <gio/gdesktopappinfo.h> // Before Qt, whose "signals" keyword breaks this header.

#include "game_mode.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDateTime>
#include <QProcess>
#include <QRegularExpression>
#include <QSettings>
#include <QStandardPaths>

namespace {
QDBusMessage notifications(const QString &method)
{
    return QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.Notifications"),
        QStringLiteral("/org/freedesktop/Notifications"), QStringLiteral("org.freedesktop.Notifications"), method);
}

QStringList categoriesOf(const QString &app)
{
    for (const auto &name : {app, app.toLower()}) {
        if (auto *info = g_desktop_app_info_new((name + QStringLiteral(".desktop")).toUtf8().constData())) {
            const auto categories = QString::fromUtf8(g_desktop_app_info_get_categories(info)).split(u';', Qt::SkipEmptyParts);
            g_object_unref(info);
            return categories;
        }
    }
    return {};
}
}

GameMode::GameMode(bool live, QObject *parent) : QObject(parent), m_live(live)
{
    if (live)
        m_automatic = QSettings().value("panel/gameModeAutomatic", true).toBool();
    m_look.setInterval(2000);
    connect(&m_look, &QTimer::timeout, this, &GameMode::askGraphics);
}

GameMode::~GameMode()
{
    holdNotifications(false);
    setShowsFps(false);
}

void GameMode::setShowsFps(bool shown)
{
    if (shown == m_showsFps)
        return;
    m_showsFps = shown;
    if (m_live) {
        auto message = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/Effects"),
            QStringLiteral("org.kde.kwin.Effects"), shown ? QStringLiteral("loadEffect") : QStringLiteral("unloadEffect"));
        message << QStringLiteral("showfps");
        QDBusConnection::sessionBus().send(message);
    }
    Q_EMIT showsFpsChanged();
}

QVariantMap GameMode::readGraphics(const QString &line)
{
    const auto fields = line.section(u'\n', 0, 0).split(u',');
    if (fields.size() != 6)
        return {};
    QVariantMap values{{"name", fields.at(0).trimmed()}};
    const char *names[] = {"use", "temperature", "memory", "memoryTotal", "watts"};
    for (int i = 0; i < 5; ++i) {
        bool valid = false;
        const auto value = fields.at(i + 1).trimmed().toDouble(&valid);
        values.insert(QLatin1String(names[i]), valid ? qRound(value) : -1);
    }
    return values;
}

void GameMode::setWatching(bool watching)
{
    if (watching == m_watching)
        return;
    m_watching = watching;
    if (watching && m_live) {
        askGraphics();
        m_look.start();
    } else {
        m_look.stop();
    }
    Q_EMIT watchingChanged();
}

void GameMode::askGraphics()
{
    static const auto program = QStandardPaths::findExecutable(QStringLiteral("nvidia-smi"));
    if (program.isEmpty() || m_asking)
        return;
    m_asking = true;
    auto *process = new QProcess(this);
    const auto done = [this, process] {
        process->deleteLater();
        m_asking = false;
        const auto values = readGraphics(QString::fromUtf8(process->readAllStandardOutput()));
        if (values != m_graphics) {
            m_graphics = values;
            Q_EMIT graphicsChanged();
        }
    };
    connect(process, &QProcess::finished, this, done);
    connect(process, &QProcess::errorOccurred, this, [done](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            done();
    });
    process->start(program, {QStringLiteral("--query-gpu=name,utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw"),
                             QStringLiteral("--format=csv,noheader,nounits")});
    QTimer::singleShot(4000, process, &QProcess::kill);
}

void GameMode::hold(bool held)
{
    if (held == m_held)
        return;
    m_held = held && m_active;
    if (!m_held)
        QTimer::singleShot(900, this, [this] { // The game gets the keyboard back first.
            if (!m_held)
                setFullscreenApp(m_app);
        });
}

bool GameMode::isGame(const QString &app, const QStringList &categories)
{
    static const QRegularExpression known(QStringLiteral(
        "^steam_app_\\d+$|^gamescope|\\.exe$|^minecraft|^retroarch|^org\\.libretro|^net\\.lutris\\..+game|^osu!?$"),
        QRegularExpression::CaseInsensitiveOption);
    // Launchers carry the same category as the games they start.
    static const QRegularExpression launcher(QStringLiteral("^(?:steam|net\\.lutris\\.lutris|lutris|heroic|com\\.heroicgameslauncher\\.hgl|bottles)$"),
        QRegularExpression::CaseInsensitiveOption);
    // Android programs carry no category. One that fills the screen is a game unless it is a system, chat or video program.
    static const QRegularExpression android(QStringLiteral("^waydroid\\."), QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression notGame(QStringLiteral("^waydroid\\.(?:com\\.android\\.|org\\.lineageos\\.|com\\.google\\.)|youtube|netflix|"
        "twitch|disney|primevideo|spotify|instagram|tiktok|musically|whatsapp|telegram|discord|browser|chrome|firefox|gallery|camera"),
        QRegularExpression::CaseInsensitiveOption);
    if (android.match(app).hasMatch())
        return !notGame.match(app).hasMatch();
    return !app.isEmpty() && !launcher.match(app).hasMatch() && (known.match(app).hasMatch() || categories.contains(QStringLiteral("Game")));
}

void GameMode::setFullscreenApp(const QString &app)
{
    m_app = app;
    if (m_held)
        return;
    m_playing = isGame(app, app.isEmpty() ? QStringList() : categoriesOf(app));
    update();
}

void GameMode::setManual(bool manual)
{
    if (manual == m_manual)
        return;
    m_manual = manual;
    update();
    Q_EMIT activeChanged();
}

void GameMode::setAutomatic(bool automatic)
{
    if (automatic == m_automatic)
        return;
    m_automatic = automatic;
    if (m_live)
        QSettings().setValue("panel/gameModeAutomatic", automatic);
    Q_EMIT automaticChanged();
    update();
}

void GameMode::update()
{
    const bool active = m_manual || (m_automatic && m_playing);
    if (active == m_active)
        return;
    m_active = active;
    const auto started = m_since;
    m_since = active ? QDateTime::currentMSecsSinceEpoch() : 0;
    holdNotifications(active);
    Q_EMIT activeChanged();
    if (!active)
        Q_EMIT ended(started);
}

void GameMode::holdNotifications(bool hold)
{
    if (!m_live)
        return;
    const auto bus = QDBusConnection::sessionBus();
    if (!hold) {
        if (m_cookie) {
            auto message = notifications(QStringLiteral("UnInhibit"));
            message << m_cookie;
            bus.send(message);
            m_cookie = 0;
        }
        return;
    }
    // The server also drops this by itself if Prizma disappears.
    auto message = notifications(QStringLiteral("Inhibit"));
    message << QStringLiteral("prizma-preview") << tr("Oyun modu") << QVariantMap();
    auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(message, 1500), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *call) {
        const QDBusPendingReply<uint> reply = *call;
        call->deleteLater();
        if (reply.isError())
            return;
        m_cookie = reply.value();
        if (!m_active)
            holdNotifications(false);
    });
}
