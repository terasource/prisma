#pragma once

#include <QObject>
#include <QStringList>

// On while a game fills a screen, or when switched on by hand. Plasma's notifications are held back meanwhile.
class GameMode final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)
    Q_PROPERTY(bool manual READ manual WRITE setManual NOTIFY activeChanged)
    Q_PROPERTY(bool automatic READ automatic WRITE setAutomatic NOTIFY automaticChanged)
    Q_PROPERTY(qint64 since READ since NOTIFY activeChanged)

public:
    explicit GameMode(bool live, QObject *parent = nullptr);
    ~GameMode() override;
    bool active() const { return m_active; }
    bool manual() const { return m_manual; }
    bool automatic() const { return m_automatic; }
    qint64 since() const { return m_since; }
    void setManual(bool manual);
    void setAutomatic(bool automatic);
    // The program that fills a screen in front, or nothing.
    void setFullscreenApp(const QString &app);
    static bool isGame(const QString &app, const QStringList &categories);

Q_SIGNALS:
    void activeChanged();
    void automaticChanged();
    void ended(qint64 since);

private:
    void update();
    void holdNotifications(bool hold);
    bool m_live, m_active = false, m_manual = false, m_automatic = true, m_playing = false;
    qint64 m_since = 0;
    uint m_cookie = 0;
};
