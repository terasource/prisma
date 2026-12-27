#include "live_wallpaper.h"

#include <KConfigGroup>
#include <KSharedConfig>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>

namespace {
const QString id = QStringLiteral("app.prizma.live");
const QStringList scenes{QStringLiteral("aurora"), QStringLiteral("waves"), QStringLiteral("stars"), QStringLiteral("silk"), QStringLiteral("video")};

QString validatedEffect(const QString &effect)
{
    return effect == u"rain" || effect == u"snow" ? effect : QStringLiteral("off");
}

QString validatedPreference(const QString &effect)
{
    return effect == u"auto" ? effect : validatedEffect(effect);
}

// Safe inside a script whatever a file is called.
QString quoted(const QString &text)
{
    const auto list = QString::fromUtf8(QJsonDocument(QJsonArray{text}).toJson(QJsonDocument::Compact));
    return list.mid(1, list.size() - 2);
}

KSharedConfig::Ptr lockConfig()
{
    const auto config = KSharedConfig::openConfig(QStringLiteral("kscreenlockerrc"), KConfig::NoGlobals);
    config->reparseConfiguration();
    return config;
}
}

LiveWallpaper::LiveWallpaper(bool live, QObject *parent) : QObject(parent), m_live(live)
{
    if (!live)
        return;
    const QSettings settings;
    m_scene = settings.value("live/scene").toString();
    if (!scenes.contains(m_scene))
        m_scene.clear();
    m_video = settings.value("live/video").toUrl();
    m_ambientEffect = validatedPreference(settings.value("live/ambientEffect").toString());
    m_ambientTint = settings.value("live/ambientTint", false).toBool();
    m_lockFace = lockConfig()->group(QStringLiteral("Greeter")).readEntry("WallpaperPlugin") == id;
    // A new version brings its own drawings.
    if (!m_scene.isEmpty() || m_lockFace)
        install(shelf());
}

QString LiveWallpaper::shelf()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/plasma/wallpapers/") + id;
}

bool LiveWallpaper::install(const QString &folder)
{
    const QString root = QStringLiteral(":/integration/wallpaper/");
    QDirIterator files(root, QDir::Files, QDirIterator::Subdirectories);
    bool any = false;
    while (files.hasNext()) {
        QFile source(files.next());
        const auto path = folder + u'/' + source.fileName().mid(root.size());
        if (!source.open(QIODevice::ReadOnly) || !QDir().mkpath(QFileInfo(path).path()))
            return false;
        any = true;
        const auto content = source.readAll();
        if (QFile known(path); known.open(QIODevice::ReadOnly) && known.readAll() == content)
            continue;
        QSaveFile target(path);
        if (!target.open(QIODevice::WriteOnly) || target.write(content) != content.size() || !target.commit())
            return false;
    }
    return any;
}

void LiveWallpaper::run(const QString &script, std::function<void(bool, const QString &)> done)
{
    auto message = QDBusMessage::createMethodCall(QStringLiteral("org.kde.plasmashell"), QStringLiteral("/PlasmaShell"),
                                                  QStringLiteral("org.kde.PlasmaShell"), QStringLiteral("evaluateScript"));
    message << script;
    message.setAutoStartService(false);
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message, 8000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [watcher, done = std::move(done)] {
        const QDBusPendingReply<QString> reply = *watcher;
        watcher->deleteLater();
        if (done)
            done(!reply.isError(), reply.isError() ? QString() : reply.value());
    });
}

QString LiveWallpaper::applyScript(const QString &scene, const QString &file, bool ambientTint, const QString &effect, qint64 expiry)
{
    // Answers with what each desktop wore before.
    return QStringLiteral(R"JS(
        var before = {};
        for (const d of desktops()) {
            if (d.wallpaperPlugin !== "app.prizma.live") before[d.id] = d.wallpaperPlugin;
            d.wallpaperPlugin = "app.prizma.live";
            d.currentConfigGroup = ["Wallpaper", "app.prizma.live", "General"];
            d.writeConfig("Scene", %1);
            d.writeConfig("Video", %2);
            d.writeConfig("Playing", true);
            d.writeConfig("AmbientTint", %3);
            d.writeConfig("AmbientEffect", %4);
            d.writeConfig("AmbientEffectUntil", %5);
        }
        print(JSON.stringify(before));
    )JS").arg(quoted(scene), quoted(file), ambientTint ? QStringLiteral("true") : QStringLiteral("false"), quoted(validatedEffect(effect)), quoted(QString::number(expiry)));
}

QString LiveWallpaper::ambientScript(bool wanted)
{
    // Preference-only: never change wallpaperPlugin or activate the wallpaper.
    return QStringLiteral(R"JS(
        for (const d of desktops()) {
            if (d.wallpaperPlugin !== "app.prizma.live") continue;
            d.currentConfigGroup = ["Wallpaper", "app.prizma.live", "General"];
            d.writeConfig("AmbientTint", %1);
        }
    )JS").arg(wanted ? QStringLiteral("true") : QStringLiteral("false"));
}

QString LiveWallpaper::effectScript(const QString &effect, qint64 expiry)
{
    // Never switch the desktop or enable the live wallpaper implicitly.
    return QStringLiteral(R"JS(
        for (const d of desktops()) {
            if (d.wallpaperPlugin !== "app.prizma.live") continue;
            d.currentConfigGroup = ["Wallpaper", "app.prizma.live", "General"];
            d.writeConfig("AmbientEffect", %1);
            d.writeConfig("AmbientEffectUntil", %2);
        }
    )JS").arg(quoted(validatedEffect(effect)), quoted(QString::number(expiry)));
}

QString LiveWallpaper::removeScript(const QVariantMap &before)
{
    return QStringLiteral(R"JS(
        const before = %1;
        for (const d of desktops())
            if (d.wallpaperPlugin === "app.prizma.live") d.wallpaperPlugin = before[d.id] || "org.kde.image";
    )JS").arg(QString::fromUtf8(QJsonDocument(QJsonObject::fromVariantMap(before)).toJson(QJsonDocument::Compact)));
}

QString LiveWallpaper::pauseScript(const QStringList &corners, bool everywhere)
{
    return QStringLiteral(R"JS(
        const corners = %1, everywhere = %2;
        for (const d of desktops()) {
            if (d.wallpaperPlugin !== "app.prizma.live" || d.screen < 0) continue;
            const place = screenGeometry(d.screen);
            const playing = !everywhere && !corners.includes(place.x + "," + place.y);
            d.currentConfigGroup = ["Wallpaper", "app.prizma.live", "General"];
            if (String(d.readConfig("Playing", true)) !== String(playing)) d.writeConfig("Playing", playing);
        }
    )JS").arg(QString::fromUtf8(QJsonDocument(QJsonArray::fromStringList(corners)).toJson(QJsonDocument::Compact)),
              everywhere ? QStringLiteral("true") : QStringLiteral("false"));
}

void LiveWallpaper::apply(const QString &scene, const QUrl &video)
{
    if (!m_live || !scenes.contains(scene) || (scene == u"video" && !QFile::exists(video.toLocalFile())))
        return;
    if (!install(shelf())) {
        Q_EMIT failed();
        return;
    }
    const auto appliedTint = m_ambientTint;
    const auto appliedEffect = resolvedEffect();
    run(applyScript(scene, video.toString(), appliedTint, appliedEffect.kind, appliedEffect.until), [this, scene, video, appliedTint, appliedEffect](bool worked, const QString &answer) {
        if (!worked) {
            Q_EMIT failed();
            return;
        }
        QSettings settings;
        // Changing from one scene to another must not forget the picture from before.
        auto before = settings.value("live/before").toMap();
        before.insert(QJsonDocument::fromJson(answer.trimmed().toUtf8()).object().toVariantMap());
        settings.setValue("live/before", before);
        settings.setValue("live/scene", scene);
        settings.setValue("live/video", video);
        m_scene = scene;
        m_video = video;
        writeLock();
        Q_EMIT changed();
        if (appliedTint != m_ambientTint) run(ambientScript(m_ambientTint));
        const auto currentEffect = resolvedEffect();
        if (appliedEffect.kind != currentEffect.kind || appliedEffect.until != currentEffect.until) syncEffect();
        run(pauseScript(m_pausedCorners, m_paused));
    });
}

void LiveWallpaper::remove()
{
    if (!m_live || m_scene.isEmpty())
        return;
    run(removeScript(QSettings().value("live/before").toMap()), [this](bool worked, const QString &) {
        if (worked)
            forget();
        else
            Q_EMIT failed();
    });
}

void LiveWallpaper::forget()
{
    if (m_scene.isEmpty())
        return;
    m_scene.clear();
    QSettings settings;
    settings.remove("live/scene");
    settings.remove("live/before");
    Q_EMIT changed();
}

void LiveWallpaper::pause(const QStringList &corners, bool everywhere)
{
    const auto wanted = everywhere ? QStringList() : corners;
    if (everywhere == m_paused && wanted == m_pausedCorners)
        return;
    m_paused = everywhere;
    m_pausedCorners = wanted;
    if (m_live && !m_scene.isEmpty())
        run(pauseScript(wanted, everywhere));
}

void LiveWallpaper::setAmbientTint(bool wanted)
{
    if (!m_live || wanted == m_ambientTint) return;
    m_ambientTint = wanted;
    QSettings().setValue("live/ambientTint", wanted);
    if (!m_scene.isEmpty()) {
        run(ambientScript(wanted), [this, wanted](bool worked, const QString &) {
            if (!worked && wanted == m_ambientTint) Q_EMIT failed();
        });
    }
    if (m_lockFace) {
        const auto config = lockConfig();
        auto group = config->group(QStringLiteral("Greeter")).group(QStringLiteral("Wallpaper")).group(id).group(QStringLiteral("General"));
        group.writeEntry("AmbientTint", wanted);
        config->syncNow();
    }
    Q_EMIT changed();
}

LiveWallpaper::EffectChoice LiveWallpaper::resolvedEffect() const
{
    if (m_ambientEffect != u"auto") return {m_ambientEffect, 0};
    const auto now = QDateTime::currentMSecsSinceEpoch();
    if (m_weatherDecorationUntil <= now || m_weatherDecorationUntil - now > 30 * 60 * 1000)
        return {QStringLiteral("off"), 0};
    return {m_weatherDecoration, m_weatherDecorationUntil};
}

void LiveWallpaper::syncEffect()
{
    if (!m_live || m_scene.isEmpty()) return;
    const auto wanted = resolvedEffect();
    run(effectScript(wanted.kind, wanted.until), [this, wanted](bool worked, const QString &) {
        const auto current = resolvedEffect();
        if (!worked && wanted.kind == current.kind && wanted.until == current.until) Q_EMIT failed();
    });
}

void LiveWallpaper::updateWeatherDecoration(const QVariantMap &weather)
{
    const auto effect = validatedEffect(weather.value("ambientEffect").toString());
    const auto until = weather.value("ambientUntil").toLongLong();
    const auto now = QDateTime::currentMSecsSinceEpoch();
    const bool fresh = effect != u"off" && until > now && until - now <= 30 * 60 * 1000;
    const auto safeEffect = fresh ? effect : QStringLiteral("off");
    const auto safeUntil = fresh ? until : 0;
    if (m_weatherDecoration == safeEffect && m_weatherDecorationUntil == safeUntil) return;
    m_weatherDecoration = safeEffect;
    m_weatherDecorationUntil = safeUntil;
    if (m_ambientEffect == u"auto") syncEffect();
}

void LiveWallpaper::setAmbientEffect(const QString &effect)
{
    if (!m_live || validatedPreference(effect) != effect || effect == m_ambientEffect) return;
    m_ambientEffect = effect;
    QSettings().setValue("live/ambientEffect", effect);
    syncEffect();
    Q_EMIT changed();
}

void LiveWallpaper::setLockFace(bool wanted)
{
    if (!m_live || wanted == m_lockFace || (wanted && !install(shelf())))
        return;
    const auto config = lockConfig();
    auto greeter = config->group(QStringLiteral("Greeter"));
    auto look = greeter.group(QStringLiteral("LnF")).group(QStringLiteral("General"));
    QSettings settings;
    if (wanted) {
        settings.setValue("live/lockBefore", greeter.readEntry("WallpaperPlugin"));
        settings.setValue("live/lockClockBefore", look.readEntry("alwaysShowClock", true));
        greeter.writeEntry("WallpaperPlugin", id);
        look.writeEntry("alwaysShowClock", false); // Ours is larger, two would overlap.
        m_lockFace = true;
        writeLock();
    } else {
        const auto before = settings.value("live/lockBefore").toString();
        if (before.isEmpty())
            greeter.deleteEntry("WallpaperPlugin");
        else
            greeter.writeEntry("WallpaperPlugin", before);
        if (settings.value("live/lockClockBefore", true).toBool())
            look.deleteEntry("alwaysShowClock");
        settings.remove("live/lockBefore");
        settings.remove("live/lockClockBefore");
        config->syncNow();
        m_lockFace = false;
    }
    Q_EMIT changed();
}

void LiveWallpaper::writeLock()
{
    if (!m_lockFace)
        return;
    const auto config = lockConfig();
    auto group = config->group(QStringLiteral("Greeter")).group(QStringLiteral("Wallpaper")).group(id).group(QStringLiteral("General"));
    group.writeEntry("Scene", m_scene.isEmpty() ? QStringLiteral("waves") : m_scene);
    group.writeEntry("Video", m_video.toString());
    group.writeEntry("LockFace", true);
    group.writeEntry("AmbientTint", m_ambientTint);
    group.writeEntry("Weather", m_weather);
    group.writeEntry("English", m_english);
    config->syncNow();
}

void LiveWallpaper::setWeather(const QString &text, bool english)
{
    if (!m_live || (text == m_weather && english == m_english))
        return;
    m_weather = text;
    m_english = english;
    writeLock();
}
