#pragma once

#include <QObject>
#include <QStringList>
#include <QTimer>
#include <QVariantMap>

// On while a game fills a screen, or when switched on by hand. Plasma's notifications are held back meanwhile.
class GameMode final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)
    Q_PROPERTY(bool manual READ manual WRITE setManual NOTIFY activeChanged)
    Q_PROPERTY(bool automatic READ automatic WRITE setAutomatic NOTIFY automaticChanged)
    Q_PROPERTY(qint64 since READ since NOTIFY activeChanged)
    // KWin's own counter of drawn frames, in a corner of the screen.
    Q_PROPERTY(bool showsFps READ showsFps WRITE setShowsFps NOTIFY showsFpsChanged)
    // Of the NVIDIA card: { name, use, temperature, memory, memoryTotal, watts }. Read only while someone looks.
    Q_PROPERTY(QVariantMap graphics READ graphics NOTIFY graphicsChanged)
    Q_PROPERTY(bool watching READ watching WRITE setWatching NOTIFY watchingChanged)

public:
    explicit GameMode(bool live, QObject *parent = nullptr);
    ~GameMode() override;
    bool active() const { return m_active; }
    bool manual() const { return m_manual; }
    bool automatic() const { return m_automatic; }
    qint64 since() const { return m_since; }
    bool showsFps() const { return m_showsFps; }
    void setShowsFps(bool shown);
    QVariantMap graphics() const { return m_graphics; }
    bool watching() const { return m_watching; }
    void setWatching(bool watching);
    // While Prizma's own game page has the keyboard, the game behind it has not ended.
    Q_INVOKABLE void hold(bool held);
    static QVariantMap readGraphics(const QString &line);
    void setManual(bool manual);
    void setAutomatic(bool automatic);
    // The program that fills a screen in front, or nothing.
    void setFullscreenApp(const QString &app);
    static bool isGame(const QString &app, const QStringList &categories);

Q_SIGNALS:
    void activeChanged();
    void automaticChanged();
    void showsFpsChanged();
    void graphicsChanged();
    void watchingChanged();
    void ended(qint64 since);

private:
    void update();
    void askGraphics();
    void holdNotifications(bool hold);
    bool m_live, m_active = false, m_manual = false, m_automatic = true, m_playing = false, m_held = false, m_showsFps = false, m_watching = false, m_asking = false;
    QString m_app;
    QVariantMap m_graphics;
    QTimer m_look;
    qint64 m_since = 0;
    uint m_cookie = 0;
};
