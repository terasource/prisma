#include <gio/gdesktopappinfo.h> // Before Qt, whose "signals" keyword breaks this header.

#include "game_mode.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDateTime>
#include <QRegularExpression>
#include <QSettings>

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
}

GameMode::~GameMode()
{
    holdNotifications(false);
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
