#pragma once

#include <QObject>

// Prizma's look for KWin's Alt+Tab. Switching it off brings back the layout that was chosen before.
class WindowSwitcher final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)

public:
    explicit WindowSwitcher(bool live, QObject *parent = nullptr);
    bool enabled() const;
    void setEnabled(bool enabled);
    static bool install(const QString &folder, const QByteArray &look = {});
    // Colours and corners of the theme, as JSON. KWin draws the switcher, so they are written into the drawing.
    Q_INVOKABLE void dress(const QString &look);
    static QByteArray drawing(const QByteArray &look);
    // Changes with the drawing: KWin keeps what it once loaded under a name until the session ends.
    static QString layoutName(const QByteArray &look = {});

Q_SIGNALS:
    void enabledChanged();

private:
    void choose();
    void keepWindowsVisible();
    bool m_live;
    QByteArray m_look;
};
