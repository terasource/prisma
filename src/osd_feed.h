#pragma once

#include <QObject>
#include <QSettings>

// Volume, brightness and similar feedback that Plasma announces. The island can show it in place of
// Plasma's own box, which is switched off only while Prizma runs and the option is on.
class OsdFeed final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool replacesDesktop READ replacesDesktop WRITE setReplacesDesktop NOTIFY replacesDesktopChanged)

public:
    explicit OsdFeed(bool live, QObject *parent = nullptr);
    ~OsdFeed() override;
    bool replacesDesktop() const { return m_replaces; }
    void setReplacesDesktop(bool value);

Q_SIGNALS:
    void progress(const QString &icon, int value, int maximum, const QString &text);
    void message(const QString &icon, const QString &text);
    void replacesDesktopChanged();

private:
    void applyDesktopSetting(bool hidden);
    bool m_live;
    bool m_replaces = false;
    bool m_hidden = false;
    QSettings m_settings;
};
