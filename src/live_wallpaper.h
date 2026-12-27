#pragma once

#include <QObject>
#include <QStringList>
#include <QUrl>
#include <QVariantMap>

#include <functional>

// Puts Prizma's moving wallpaper on Plasma's desktops and lock screen, and takes it off again.
class LiveWallpaper final : public QObject
{
    Q_OBJECT
    // "aurora", "waves", "stars", "silk", "video" or nothing.
    Q_PROPERTY(QString scene READ scene NOTIFY changed)
    Q_PROPERTY(QUrl video READ video NOTIFY changed)
    Q_PROPERTY(QString ambientEffect READ ambientEffect WRITE setAmbientEffect NOTIFY changed)
    Q_PROPERTY(bool ambientTint READ ambientTint WRITE setAmbientTint NOTIFY changed)
    Q_PROPERTY(bool lockFace READ lockFace WRITE setLockFace NOTIFY changed)

public:
    explicit LiveWallpaper(bool live, QObject *parent = nullptr);
    QString scene() const { return m_scene; }
    QUrl video() const { return m_video; }
    QString ambientEffect() const { return m_ambientEffect; }
    void setAmbientEffect(const QString &effect);
    void updateWeatherDecoration(const QVariantMap &weather);
    bool ambientTint() const { return m_ambientTint; }
    void setAmbientTint(bool wanted);
    bool lockFace() const { return m_lockFace; }
    Q_INVOKABLE void apply(const QString &scene, const QUrl &video = {});
    // Brings back what was there before.
    Q_INVOKABLE void remove();
    // An ordinary picture has taken the place.
    Q_INVOKABLE void forget();
    void setLockFace(bool wanted);
    Q_INVOKABLE void setWeather(const QString &text, bool english);
    // Displays, by the corner "x,y" of their place, on which nobody can see the wallpaper.
    void pause(const QStringList &corners, bool everywhere);
    static bool install(const QString &folder);
    static QString pauseScript(const QStringList &corners, bool everywhere);
    static QString applyScript(const QString &scene, const QString &file, bool ambientTint = false, const QString &effect = QStringLiteral("off"), qint64 expiry = 0);
    static QString ambientScript(bool wanted);
    static QString effectScript(const QString &effect, qint64 expiry = 0);
    static QString removeScript(const QVariantMap &before);

Q_SIGNALS:
    void changed();
    void failed();

private:
    void run(const QString &script, std::function<void(bool, const QString &)> done = {});
    struct EffectChoice { QString kind; qint64 until; };
    EffectChoice resolvedEffect() const;
    void syncEffect();
    void writeLock();
    static QString shelf();
    bool m_live, m_lockFace = false, m_paused = false;
    QString m_scene, m_weather, m_ambientEffect = QStringLiteral("off");
    QString m_weatherDecoration = QStringLiteral("off");
    qint64 m_weatherDecorationUntil = 0;
    QUrl m_video;
    QStringList m_pausedCorners;
    bool m_english = false, m_ambientTint = false;
};
